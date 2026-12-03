// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IGranaryFactory, ISilo} from "../interfaces/Interfaces.sol";
import {IStrategy} from "./IStrategy.sol";

/// @title LendingStrategy
/// @notice Supplies Silo USDG to an ERC-4626 lending vault. Always on, no leverage.
/// @dev Every Silo has a separate share balance. Funds are returned only to the
///      Silo that deposited them. Share and asset movements are measured by
///      balance difference instead of trusting return values alone. Approvals
///      are exact amounts and are reset to zero after every use.
contract LendingStrategy is IStrategy, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The asset accepted by this strategy.
    address public immutable assetToken;

    /// @notice The ERC-4626 vault that receives supplied funds.
    IERC4626 public immutable vault;

    /// @notice The vault shares held for each Silo.
    mapping(address silo => uint256 shares) public sharesPerSilo;

    /// @notice Emitted when a Silo deposits into the strategy.
    /// @param silo The Silo that deposited.
    /// @param amount The asset amount accepted.
    /// @param shares The vault shares received.
    event StrategyDeposited(address indexed silo, uint256 amount, uint256 shares);

    /// @notice Emitted when a Silo withdraws from the strategy.
    /// @param silo The Silo that withdrew.
    /// @param amount The asset amount returned.
    /// @param shares The vault shares redeemed.
    event StrategyWithdrawn(address indexed silo, uint256 amount, uint256 shares);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a zero amount is supplied where an amount is required.
    error ZeroAmount();

    /// @notice Thrown when the caller is not the Silo named in the call.
    error NotSiloCaller();

    /// @notice Thrown when the named Silo is not registered with its factory.
    error NotRegisteredSilo();

    /// @notice Thrown when the vault asset does not match the strategy asset.
    error VaultAssetMismatch();

    /// @notice Creates the strategy for one ERC-4626 vault.
    /// @param asset_ The asset accepted by this strategy.
    /// @param vault_ The ERC-4626 vault address.
    constructor(address asset_, address vault_) {
        if (asset_ == address(0) || vault_ == address(0)) revert ZeroAddress();
        if (IERC4626(vault_).asset() != asset_) revert VaultAssetMismatch();
        assetToken = asset_;
        vault = IERC4626(vault_);
    }

    /// @notice Returns the asset this strategy accepts from Silos.
    /// @return The asset token address.
    function asset() external view returns (address) {
        return assetToken;
    }

    /// @notice Deposits Silo funds into the lending vault.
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
        uint256 sharesBefore = vault.balanceOf(address(this));
        token.forceApprove(address(vault), received);
        vault.deposit(received, address(this));
        token.forceApprove(address(vault), 0);
        uint256 sharesReceived = vault.balanceOf(address(this)) - sharesBefore;
        sharesPerSilo[silo] += sharesReceived;
        emit StrategyDeposited(silo, received, sharesReceived);
        return received;
    }

    /// @notice Withdraws Silo funds from the lending vault back to the Silo.
    /// @dev When the requested amount exceeds the Silo position, the full
    ///      position is redeemed and the actual amount is returned.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of the strategy asset requested.
    /// @return returned The amount actually returned to the Silo.
    function withdraw(address silo, uint256 amount) external nonReentrant returns (uint256 returned) {
        _checkSilo(silo);
        if (amount == 0) revert ZeroAmount();
        uint256 shares = sharesPerSilo[silo];
        if (shares == 0) return 0;
        uint256 sharesNeeded = vault.previewWithdraw(amount);
        if (sharesNeeded > shares) sharesNeeded = shares;
        return _redeem(silo, sharesNeeded);
    }

    /// @notice Withdraws the full Silo balance from the lending vault back to the Silo.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @return returned The amount actually returned to the Silo.
    function withdrawAll(address silo) external nonReentrant returns (uint256 returned) {
        _checkSilo(silo);
        uint256 shares = sharesPerSilo[silo];
        if (shares == 0) return 0;
        return _redeem(silo, shares);
    }

    /// @notice Returns the current value of a Silo position, in strategy asset terms.
    /// @param silo The Silo to query.
    /// @return The Silo balance held by this strategy.
    function balanceOf(address silo) external view returns (uint256) {
        uint256 shares = sharesPerSilo[silo];
        if (shares == 0) return 0;
        return vault.previewRedeem(shares);
    }

    /// @notice Redeems vault shares directly to a Silo and measures the result.
    /// @param silo The Silo that receives the assets.
    /// @param shares The shares to redeem.
    /// @return returned The amount actually received by the Silo.
    function _redeem(address silo, uint256 shares) internal returns (uint256 returned) {
        IERC20 token = IERC20(assetToken);
        uint256 siloBefore = token.balanceOf(silo);
        sharesPerSilo[silo] -= shares;
        vault.redeem(shares, silo, address(this));
        returned = token.balanceOf(silo) - siloBefore;
        emit StrategyWithdrawn(silo, returned, shares);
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
