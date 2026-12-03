// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Ownable2Step, Ownable} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IGranaryFactory, ISilo} from "./interfaces/Interfaces.sol";

/// @title YieldReserve
/// @notice Holds reward tokens that the protocol has funded in advance.
/// @dev Yield is credited to a Silo only against tokens already held by this
///      contract. Yield is never created from nothing. A payout either settles
///      the full reserved amount to the Silo owner or reverts. The factory is
///      set once after deployment because the reserve is deployed before the
///      factory in the deployment order.
contract YieldReserve is Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The Granary factory. Set once by the owner after deployment.
    address public factory;

    /// @notice The reserved amount per Silo.
    mapping(address silo => uint256 amount) public reserved;

    /// @notice The total reserved amount per asset.
    mapping(address asset => uint256 amount) public totalReserved;

    /// @notice Emitted when the factory is set.
    /// @param factory The factory address.
    event FactorySet(address indexed factory);

    /// @notice Emitted when reward tokens are funded into the reserve.
    /// @param asset The funded asset.
    /// @param funder The address that funded the reserve.
    /// @param amount The amount actually received.
    event Funded(address indexed asset, address indexed funder, uint256 amount);

    /// @notice Emitted when yield is reserved for a Silo.
    /// @param silo The Silo credited.
    /// @param asset The asset credited.
    /// @param amount The amount reserved.
    event Credited(address indexed silo, address indexed asset, uint256 amount);

    /// @notice Emitted when reserved yield is paid to a Silo owner.
    /// @param silo The Silo paid out.
    /// @param owner The owner that received the payout.
    /// @param asset The asset paid out.
    /// @param amount The amount paid.
    event PaidOut(address indexed silo, address indexed owner, address indexed asset, uint256 amount);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a zero amount is supplied where an amount is required.
    error ZeroAmount();

    /// @notice Thrown when the factory has already been set.
    error FactoryAlreadySet();

    /// @notice Thrown when the factory has not been set yet.
    error FactoryNotSet();

    /// @notice Thrown when the caller is not a registered Silo.
    error NotSilo();

    /// @notice Thrown when a credit exceeds the unreserved funded balance.
    error InsufficientAvailable();

    /// @notice Thrown when a payout amount does not equal the full reserved amount.
    error PayoutNotFullAmount();

    /// @notice Creates the reserve. The owner must be the timelock after setup.
    /// @param initialOwner The initial owner address.
    constructor(address initialOwner) Ownable(initialOwner) {
        if (initialOwner == address(0)) revert ZeroAddress();
    }

    /// @notice Sets the factory address. Callable once by the owner.
    /// @param factory_ The factory address.
    function setFactory(address factory_) external onlyOwner {
        if (factory_ == address(0)) revert ZeroAddress();
        if (factory != address(0)) revert FactoryAlreadySet();
        factory = factory_;
        emit FactorySet(factory_);
    }

    /// @notice Funds the reserve with reward tokens. Callable by anyone.
    /// @dev The received amount is measured by balance difference so that
    ///      non-standard token behavior cannot overstate the funding.
    /// @param asset The asset to fund.
    /// @param amount The amount to pull from the caller.
    function fund(address asset, uint256 amount) external nonReentrant {
        if (asset == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        uint256 balanceBefore = IERC20(asset).balanceOf(address(this));
        // slither-disable-next-line reentrancy-balance
        IERC20(asset).safeTransferFrom(msg.sender, address(this), amount);
        uint256 received = IERC20(asset).balanceOf(address(this)) - balanceBefore;
        if (received == 0) revert ZeroAmount();
        emit Funded(asset, msg.sender, received);
    }

    /// @notice Reserves funded yield for the calling Silo.
    /// @dev Only a registered Silo may call this function, and only for itself.
    /// @param amount The amount to reserve.
    function credit(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        address silo = msg.sender;
        address asset = _siloAsset(silo);
        if (amount > available(asset)) revert InsufficientAvailable();
        reserved[silo] += amount;
        totalReserved[asset] += amount;
        emit Credited(silo, asset, amount);
    }

    /// @notice Pays the full reserved amount of the calling Silo to its owner.
    /// @dev The payout is all or nothing. The amount must equal the full
    ///      reserved balance of the calling Silo.
    /// @param owner The Silo owner that receives the payout.
    /// @param amount The full reserved amount to pay out.
    function payout(address owner, uint256 amount) external nonReentrant {
        if (owner == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        address silo = msg.sender;
        address asset = _siloAsset(silo);
        if (ISilo(silo).owner() != owner) revert PayoutNotFullAmount();
        if (reserved[silo] != amount) revert PayoutNotFullAmount();
        reserved[silo] = 0;
        totalReserved[asset] -= amount;
        IERC20(asset).safeTransfer(owner, amount);
        emit PaidOut(silo, owner, asset, amount);
    }

    /// @notice Returns the unreserved funded balance for an asset.
    /// @param asset The asset token address.
    /// @return The available amount.
    function available(address asset) public view returns (uint256) {
        return IERC20(asset).balanceOf(address(this)) - totalReserved[asset];
    }

    /// @notice Returns the asset of a registered Silo after checking registration.
    /// @param silo The Silo address.
    /// @return The Silo asset.
    function _siloAsset(address silo) internal view returns (address) {
        if (factory == address(0)) revert FactoryNotSet();
        if (!IGranaryFactory(factory).isSilo(silo)) revert NotSilo();
        return ISilo(silo).asset();
    }
}
