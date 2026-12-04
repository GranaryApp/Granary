// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title SheafBasket
/// @notice A fully backed basket of allow-listed Stock Tokens, redeemable in kind.
/// @dev Basket units are an ERC20 token implemented in this contract so that
///      EIP-1167 clones can set their own name and symbol at initialization.
///      Minting and redeeming are always in kind: prices never decide how many
///      units a user receives. Deposits round up and redemptions round down,
///      so rounding always favors the basket by at most one wei per
///      constituent. Unbundling is free and can never be paused. When a Stock
///      Token transfer fails during redemption, for example because the issuer
///      paused the token or blocked the address, every other constituent is
///      still paid out and the held-back amount is recorded as an owed balance
///      that the user can claim later.
contract SheafBasket is Initializable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The number of basket units in one whole unit, in wei terms.
    uint256 public constant UNIT = 1e18;

    /// @notice The basis point denominator.
    uint256 public constant BPS_DENOMINATOR = 10_000;

    /// @notice The hard cap on the mint fee, in basis points.
    uint16 public constant MAX_MINT_FEE_BPS = 50;

    /// @notice The basket token name.
    string public name;

    /// @notice The basket token symbol.
    string public symbol;

    /// @notice The basket token decimals. Always 18.
    uint8 public constant decimals = 18;

    /// @notice The total basket units in existence.
    uint256 public totalSupply;

    /// @notice The factory that created this basket.
    address public factory;

    /// @notice The recipient of mint fees, paid in basket units.
    address public feeRecipient;

    /// @notice The mint fee in basis points, taken in basket units.
    uint16 public mintFeeBps;

    /// @notice The constituent tokens.
    address[] public constituents;

    /// @notice The target weight of each constituent, in basis points.
    uint16[] public weightsBps;

    /// @notice The amount of each constituent backing one whole unit.
    uint256[] public unitAmounts;

    /// @notice Basket unit balances.
    mapping(address account => uint256 balance) public balanceOf;

    /// @notice Basket unit allowances.
    mapping(address owner => mapping(address spender => uint256 amount)) public allowance;

    /// @notice Amounts held back from redemptions, claimable later.
    mapping(address user => mapping(address token => uint256 amount)) public owed;

    /// @notice Emitted on every basket unit transfer.
    /// @param from The sender.
    /// @param to The recipient.
    /// @param value The amount transferred.
    event Transfer(address indexed from, address indexed to, uint256 value);

    /// @notice Emitted on every allowance change.
    /// @param owner The token owner.
    /// @param spender The approved spender.
    /// @param value The new allowance.
    event Approval(address indexed owner, address indexed spender, uint256 value);

    /// @notice Emitted when a user bundles constituents into basket units.
    /// @param user The user that bundled.
    /// @param units The total units minted, including the fee units.
    /// @param feeUnits The units minted to the fee recipient.
    event Bundled(address indexed user, uint256 units, uint256 feeUnits);

    /// @notice Emitted when a user unbundles basket units into constituents.
    /// @param user The user that unbundled.
    /// @param units The units burned.
    event Unbundled(address indexed user, uint256 units);

    /// @notice Emitted when a redemption payout is held back as an owed balance.
    /// @param user The user owed the amount.
    /// @param token The constituent token.
    /// @param amount The held-back amount.
    event OwedRecorded(address indexed user, address indexed token, uint256 amount);

    /// @notice Emitted when a user claims an owed balance.
    /// @param user The user that claimed.
    /// @param token The constituent token.
    /// @param amount The amount paid.
    event OwedClaimed(address indexed user, address indexed token, uint256 amount);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a zero amount is supplied where an amount is required.
    error ZeroAmount();

    /// @notice Thrown when the mint fee exceeds the hard cap.
    error FeeAboveCap();

    /// @notice Thrown when constituent arrays have mismatched or invalid lengths.
    error InvalidConstituents();

    /// @notice Thrown when less than the required amount is received from a transfer.
    error InsufficientReceived();

    /// @notice Thrown when a user tries to unbundle more units than held.
    error InsufficientUnits();

    /// @notice Thrown when an owed claim transfer fails.
    error ClaimFailed();

    /// @notice Thrown when there is no owed balance to claim.
    error NoOwedBalance();

    /// @notice Disables initializers on the implementation contract.
    constructor() {
        _disableInitializers();
    }

    /// @notice Initialization parameters for a basket clone.
    struct InitParams {
        string name;
        string symbol;
        address[] tokens;
        uint16[] weights;
        uint256[] unitAmounts;
        uint16 mintFeeBps;
        address feeRecipient;
        address factory;
    }

    /// @notice Initializes a basket clone. Callable exactly once.
    /// @param params The initialization parameters.
    function initialize(InitParams calldata params) external initializer {
        if (params.feeRecipient == address(0) || params.factory == address(0)) revert ZeroAddress();
        if (params.mintFeeBps > MAX_MINT_FEE_BPS) revert FeeAboveCap();
        if (
            params.tokens.length == 0 || params.tokens.length != params.weights.length
                || params.tokens.length != params.unitAmounts.length
        ) {
            revert InvalidConstituents();
        }
        name = params.name;
        symbol = params.symbol;
        mintFeeBps = params.mintFeeBps;
        feeRecipient = params.feeRecipient;
        factory = params.factory;
        _storeConstituents(params.tokens, params.weights, params.unitAmounts);
    }

    /// @notice Stores the constituent arrays after validation.
    /// @param tokens The constituent tokens.
    /// @param weights The target weight of each constituent, in basis points.
    /// @param unitAmounts_ The amount of each constituent backing one whole unit.
    function _storeConstituents(address[] calldata tokens, uint16[] calldata weights, uint256[] calldata unitAmounts_)
        internal
    {
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokens[i] == address(0) || unitAmounts_[i] == 0) revert InvalidConstituents();
            constituents.push(tokens[i]);
            weightsBps.push(weights[i]);
            unitAmounts.push(unitAmounts_[i]);
        }
    }

    /// @notice Bundles constituents into basket units, in kind.
    /// @dev Required amounts round up in favor of the basket. The mint fee is
    ///      taken in basket units so that backing stays exact.
    /// @param units The total units to mint, including the fee units.
    function bundle(uint256 units) external nonReentrant {
        if (units == 0) revert ZeroAmount();
        uint256 count = constituents.length;
        for (uint256 i = 0; i < count; i++) {
            uint256 required = _requiredFor(units, unitAmounts[i]);
            IERC20 token = IERC20(constituents[i]);
            uint256 balanceBefore = token.balanceOf(address(this));
            // slither-disable-next-line reentrancy-balance
            token.safeTransferFrom(msg.sender, address(this), required);
            uint256 received = token.balanceOf(address(this)) - balanceBefore;
            if (received < required) revert InsufficientReceived();
        }
        uint256 feeUnits = (units * mintFeeBps) / BPS_DENOMINATOR;
        _mint(msg.sender, units - feeUnits);
        if (feeUnits > 0) {
            _mint(feeRecipient, feeUnits);
        }
        emit Bundled(msg.sender, units, feeUnits);
    }

    /// @notice Unbundles basket units into constituents, in kind. Free and never pausable.
    /// @dev Payout amounts round down in favor of the basket. A failed
    ///      constituent transfer is recorded as an owed balance and never
    ///      blocks the other payouts.
    /// @param units The units to burn.
    function unbundle(uint256 units) external nonReentrant {
        if (units == 0) revert ZeroAmount();
        if (balanceOf[msg.sender] < units) revert InsufficientUnits();
        _burn(msg.sender, units);
        uint256 count = constituents.length;
        for (uint256 i = 0; i < count; i++) {
            uint256 payout = (units * unitAmounts[i]) / UNIT;
            if (payout == 0) continue;
            address token = constituents[i];
            if (!_tryTransfer(token, msg.sender, payout)) {
                owed[msg.sender][token] += payout;
                emit OwedRecorded(msg.sender, token, payout);
            }
        }
        emit Unbundled(msg.sender, units);
    }

    /// @notice Claims an owed balance for one constituent token.
    /// @dev Reverts when the transfer still fails, so the owed balance is kept.
    /// @param token The constituent token to claim.
    function claimOwed(address token) external nonReentrant {
        uint256 amount = owed[msg.sender][token];
        if (amount == 0) revert NoOwedBalance();
        owed[msg.sender][token] = 0;
        if (!_tryTransfer(token, msg.sender, amount)) revert ClaimFailed();
        emit OwedClaimed(msg.sender, token, amount);
    }

    /// @notice Returns the constituent amounts required to bundle units.
    /// @param units The units to bundle.
    /// @return required The required amount per constituent.
    function previewBundle(uint256 units) external view returns (uint256[] memory required) {
        required = new uint256[](constituents.length);
        for (uint256 i = 0; i < constituents.length; i++) {
            required[i] = _requiredFor(units, unitAmounts[i]);
        }
    }

    /// @notice Returns the constituent amounts paid out for unbundling units.
    /// @param units The units to unbundle.
    /// @return payouts The payout amount per constituent.
    function previewUnbundle(uint256 units) external view returns (uint256[] memory payouts) {
        payouts = new uint256[](constituents.length);
        for (uint256 i = 0; i < constituents.length; i++) {
            payouts[i] = (units * unitAmounts[i]) / UNIT;
        }
    }

    /// @notice Returns the number of constituents.
    /// @return The constituent count.
    function constituentCount() external view returns (uint256) {
        return constituents.length;
    }

    /// @notice Returns one constituent by index.
    /// @param index The constituent index.
    /// @return token The constituent token.
    /// @return weightBps The target weight in basis points.
    /// @return unitAmount The amount backing one whole unit.
    function constituentAt(uint256 index) external view returns (address token, uint16 weightBps, uint256 unitAmount) {
        return (constituents[index], weightsBps[index], unitAmounts[index]);
    }

    /// @notice Transfers basket units to a recipient.
    /// @param to The recipient.
    /// @param value The amount to transfer.
    /// @return True when the transfer succeeds.
    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    /// @notice Approves a spender to transfer basket units.
    /// @param spender The approved spender.
    /// @param value The allowance amount.
    /// @return True when the approval succeeds.
    function approve(address spender, uint256 value) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    /// @notice Transfers basket units from an owner using an allowance.
    /// @param from The token owner.
    /// @param to The recipient.
    /// @param value The amount to transfer.
    /// @return True when the transfer succeeds.
    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < value) revert InsufficientUnits();
            allowance[from][msg.sender] = allowed - value;
        }
        _transfer(from, to, value);
        return true;
    }

    /// @notice Returns the amount of one constituent required for units, rounded up.
    /// @param units The units to bundle.
    /// @param unitAmount The amount backing one whole unit.
    /// @return The required amount.
    function _requiredFor(uint256 units, uint256 unitAmount) internal pure returns (uint256) {
        return (units * unitAmount + UNIT - 1) / UNIT;
    }

    /// @notice Tries to transfer a constituent token without reverting on failure.
    /// @dev Success means the call succeeded and the token either returned
    ///      nothing (USDT-style) or returned the boolean true. A failed call,
    ///      a false return, or malformed returndata (anything that is neither
    ///      empty nor a 32-byte true) all count as failure, never as a revert,
    ///      so one non-standard token cannot break the failure isolation of
    ///      unbundle for the other constituents. This function exists for that
    ///      isolation; it must not assume standard bool returndata.
    /// @param token The token to transfer.
    /// @param to The recipient.
    /// @param amount The amount to transfer.
    /// @return True when the transfer succeeded.
    function _tryTransfer(address token, address to, uint256 amount) internal returns (bool) {
        (bool success, bytes memory returndata) =
            token.call(abi.encodeWithSelector(IERC20.transfer.selector, to, amount));
        if (!success) return false;
        if (returndata.length == 0) return true;
        if (returndata.length < 32) return false;
        uint256 word;
        assembly {
            word := mload(add(returndata, 32))
        }
        return word == 1;
    }

    /// @notice Moves basket units between accounts.
    /// @param from The sender.
    /// @param to The recipient.
    /// @param value The amount to move.
    function _transfer(address from, address to, uint256 value) internal {
        if (to == address(0)) revert ZeroAddress();
        if (balanceOf[from] < value) revert InsufficientUnits();
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }

    /// @notice Mints basket units to an account.
    /// @param to The recipient.
    /// @param value The amount to mint.
    function _mint(address to, uint256 value) internal {
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    /// @notice Burns basket units from an account.
    /// @param from The account to burn from.
    /// @param value The amount to burn.
    function _burn(address from, uint256 value) internal {
        balanceOf[from] -= value;
        totalSupply -= value;
        emit Transfer(from, address(0), value);
    }
}
