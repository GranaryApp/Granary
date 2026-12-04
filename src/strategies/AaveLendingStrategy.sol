// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IGranaryFactory, ISilo} from "../interfaces/Interfaces.sol";
import {IStrategy} from "./IStrategy.sol";

/// @notice Minimal Aave V3 Pool surface used by this strategy.
interface IAavePool {
    function supply(address asset, uint256 amount, address onBehalfOf, uint16 referralCode) external;
    function withdraw(address asset, uint256 amount, address to) external returns (uint256);
    function getReserveNormalizedIncome(address asset) external view returns (uint256);
}

/// @notice Minimal Aave V3 aToken surface used by this strategy.
interface IAToken {
    function scaledBalanceOf(address user) external view returns (uint256);
    function UNDERLYING_ASSET_ADDRESS() external view returns (address);
}

/// @title AaveLendingStrategy
/// @notice Supplies Silo funds to an Aave V3 lending market (LayerBank on Robinhood Chain).
/// @dev Every Silo has a separate scaled aToken balance. Funds are returned only to the
///      Silo that deposited them. Scaled balances and asset movements are measured by
///      balance difference instead of trusting return values alone. Approvals are exact
///      amounts and are reset to zero after every use. Unlike the ERC-4626 LendingStrategy,
///      positions here are tracked in scaled aToken units and valued with the reserve's
///      normalized income index.
contract AaveLendingStrategy is IStrategy, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice Aave ray precision (1e27).
    uint256 internal constant RAY = 1e27;

    /// @notice The asset accepted by this strategy.
    address public immutable assetToken;

    /// @notice The Aave V3 Pool that receives supplied funds.
    IAavePool public immutable pool;

    /// @notice The aToken minted by the Pool for this asset.
    IAToken public immutable aToken;

    /// @notice The scaled aToken balance held for each Silo.
    mapping(address silo => uint256 scaled) public scaledPerSilo;

    /// @notice Emitted when a Silo deposits into the strategy.
    /// @param silo The Silo that deposited.
    /// @param amount The asset amount accepted.
    /// @param scaled The scaled aToken amount received.
    event StrategyDeposited(address indexed silo, uint256 amount, uint256 scaled);

    /// @notice Emitted when a Silo withdraws from the strategy.
    /// @param silo The Silo that withdrew.
    /// @param amount The asset amount returned.
    /// @param scaled The scaled aToken amount redeemed.
    event StrategyWithdrawn(address indexed silo, uint256 amount, uint256 scaled);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a zero amount is supplied where an amount is required.
    error ZeroAmount();

    /// @notice Thrown when the caller is not the Silo named in the call.
    error NotSiloCaller();

    /// @notice Thrown when the named Silo is not registered with its factory.
    error NotRegisteredSilo();

    /// @notice Thrown when the aToken underlying does not match the strategy asset.
    error VaultAssetMismatch();

    /// @notice Creates the strategy for one Aave V3 reserve.
    /// @param asset_ The asset accepted by this strategy.
    /// @param pool_ The Aave V3 Pool address.
    /// @param aToken_ The aToken address for the asset reserve.
    constructor(address asset_, address pool_, address aToken_) {
        if (asset_ == address(0) || pool_ == address(0) || aToken_ == address(0)) revert ZeroAddress();
        if (IAToken(aToken_).UNDERLYING_ASSET_ADDRESS() != asset_) revert VaultAssetMismatch();
        assetToken = asset_;
        pool = IAavePool(pool_);
        aToken = IAToken(aToken_);
    }

    /// @notice Returns the asset this strategy accepts from Silos.
    /// @return The asset token address.
    function asset() external view returns (address) {
        return assetToken;
    }

    /// @notice Deposits Silo funds into the Aave reserve.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of the strategy asset to deposit.
    /// @return accepted The amount actually accepted by the strategy.
    function deposit(address silo, uint256 amount) external nonReentrant returns (uint256 accepted) {
        _checkSilo(silo);
        if (amount == 0) revert ZeroAmount();
        IERC20 token = IERC20(assetToken);
        uint256 balanceBefore = token.balanceOf(address(this));
        // slither-disable-next-line arbitrary-send-erc20,reentrancy-balance
        token.safeTransferFrom(silo, address(this), amount);
        uint256 received = token.balanceOf(address(this)) - balanceBefore;
        if (received == 0) revert ZeroAmount();
        uint256 scaledBefore = aToken.scaledBalanceOf(address(this));
        token.forceApprove(address(pool), received);
        pool.supply(assetToken, received, address(this), 0);
        token.forceApprove(address(pool), 0);
        uint256 scaledReceived = aToken.scaledBalanceOf(address(this)) - scaledBefore;
        scaledPerSilo[silo] += scaledReceived;
        emit StrategyDeposited(silo, received, scaledReceived);
        return received;
    }

    /// @notice Withdraws Silo funds from the Aave reserve back to the Silo.
    /// @dev When the requested amount exceeds the Silo position, the full
    ///      position is redeemed and the actual amount is returned.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of the strategy asset requested.
    /// @return returned The amount actually returned to the Silo.
    function withdraw(address silo, uint256 amount) external nonReentrant returns (uint256 returned) {
        _checkSilo(silo);
        if (amount == 0) revert ZeroAmount();
        uint256 scaled = scaledPerSilo[silo];
        if (scaled == 0) return 0;
        uint256 value = _valueOf(scaled);
        uint256 target = amount < value ? amount : value;
        return _redeem(silo, target);
    }

    /// @notice Withdraws the full Silo balance from the Aave reserve back to the Silo.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @return returned The amount actually returned to the Silo.
    function withdrawAll(address silo) external nonReentrant returns (uint256 returned) {
        _checkSilo(silo);
        uint256 scaled = scaledPerSilo[silo];
        if (scaled == 0) return 0;
        return _redeem(silo, _valueOf(scaled));
    }

    /// @notice Returns the current value of a Silo position, in strategy asset terms.
    /// @param silo The Silo to query.
    /// @return The Silo balance held by this strategy.
    function balanceOf(address silo) external view returns (uint256) {
        uint256 scaled = scaledPerSilo[silo];
        if (scaled == 0) return 0;
        return _valueOf(scaled);
    }

    /// @notice Values a scaled aToken amount with the reserve's normalized income index.
    /// @param scaled The scaled aToken amount.
    /// @return The underlying asset value.
    function _valueOf(uint256 scaled) internal view returns (uint256) {
        return (scaled * pool.getReserveNormalizedIncome(assetToken)) / RAY;
    }

    /// @notice Withdraws an underlying amount from the Pool directly to a Silo and measures the result.
    /// @dev The Silo's scaled balance is reduced by the exact scaled amount the Pool burned,
    ///      measured by balance difference, so rounding can never over-debit a Silo.
    /// @param silo The Silo that receives the assets.
    /// @param amount The underlying amount to withdraw.
    /// @return returned The amount actually received by the Silo.
    function _redeem(address silo, uint256 amount) internal returns (uint256 returned) {
        IERC20 token = IERC20(assetToken);
        uint256 siloBefore = token.balanceOf(silo);
        uint256 scaledBefore = aToken.scaledBalanceOf(address(this));
        pool.withdraw(assetToken, amount, silo);
        // The burned scaled amount is only known once the Pool withdraw
        // returns, so this debit must follow the external call. Reentry
        // during the withdraw is blocked by the nonReentrant guard on
        // every public entry point.
        uint256 scaledBurned = scaledBefore - aToken.scaledBalanceOf(address(this));
        scaledPerSilo[silo] -= scaledBurned;
        returned = token.balanceOf(silo) - siloBefore;
        emit StrategyWithdrawn(silo, returned, scaledBurned);
    }

    /// @notice Checks that the caller is a registered Silo acting for itself.
    /// @param silo The Silo named in the call.
    function _checkSilo(address silo) internal view {
        if (silo == address(0)) revert ZeroAddress();
        if (msg.sender != silo) revert NotSiloCaller();
        address factory = ISilo(silo).factory();
        if (factory == address(0) || !IGranaryFactory(factory).isSilo(silo)) revert NotRegisteredSilo();
    }
}
