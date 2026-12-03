// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Ownable2Step, Ownable} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {SheafBasket} from "./SheafBasket.sol";

/// @title SheafFactory
/// @notice Creates fully backed Stock Token baskets from allow-listed constituents.
/// @dev Weights are target weights in basis points and must sum to 10,000. The
///      binding backing amounts are the per-unit constituent amounts supplied
///      at creation, because minting and redeeming are in kind and prices never
///      decide how many units a user receives. The mint fee is hard-capped at
///      50 basis points in code. Admin functions are owned by the timelock
///      after setup.
contract SheafFactory is Ownable2Step, ReentrancyGuard {
    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The minimum number of constituents in a basket.
    uint256 public constant MIN_CONSTITUENTS = 2;

    /// @notice The maximum number of constituents in a basket.
    uint256 public constant MAX_CONSTITUENTS = 10;

    /// @notice The basis point denominator.
    uint256 public constant BPS_DENOMINATOR = 10_000;

    /// @notice The hard cap on the mint fee, in basis points.
    uint16 public constant MAX_MINT_FEE_BPS = 50;

    /// @notice The default mint fee, in basis points.
    uint16 public constant DEFAULT_MINT_FEE_BPS = 30;

    /// @notice The basket implementation cloned for every new basket.
    address public immutable basketImplementation;

    /// @notice The recipient of mint fees, paid in basket units.
    address public feeRecipient;

    /// @notice The mint fee applied to new baskets, in basis points.
    uint16 public mintFeeBps;

    /// @notice Whether a token is on the Stock Token allow-list.
    mapping(address token => bool allowed) public isAllowlisted;

    /// @notice Whether an address is a basket created by this factory.
    mapping(address basket => bool registered) public isBasket;

    /// @notice Every basket created by this factory.
    address[] public baskets;

    /// @notice Emitted when a basket is created.
    /// @param creator The basket creator.
    /// @param basket The new basket address.
    event BasketCreated(address indexed creator, address indexed basket);

    /// @notice Emitted when an allow-list flag changes.
    /// @param token The token.
    /// @param allowed The new allow-list flag.
    event AllowlistSet(address indexed token, bool allowed);

    /// @notice Emitted when the mint fee changes.
    /// @param mintFeeBps The new mint fee in basis points.
    event MintFeeSet(uint16 mintFeeBps);

    /// @notice Emitted when the fee recipient changes.
    /// @param feeRecipient The new fee recipient.
    event FeeRecipientSet(address indexed feeRecipient);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when the mint fee exceeds the hard cap.
    error FeeAboveCap();

    /// @notice Thrown when basket parameters are invalid.
    error InvalidBasket();

    /// @notice Creates the factory with the initial Stock Token allow-list.
    /// @param initialOwner The initial owner address.
    /// @param basketImplementation_ The basket implementation address.
    /// @param feeRecipient_ The initial fee recipient.
    /// @param initialAllowlist The initial allow-listed Stock Tokens.
    constructor(
        address initialOwner,
        address basketImplementation_,
        address feeRecipient_,
        address[] memory initialAllowlist
    ) Ownable(initialOwner) {
        if (initialOwner == address(0) || basketImplementation_ == address(0) || feeRecipient_ == address(0)) {
            revert ZeroAddress();
        }
        basketImplementation = basketImplementation_;
        feeRecipient = feeRecipient_;
        mintFeeBps = DEFAULT_MINT_FEE_BPS;
        for (uint256 i = 0; i < initialAllowlist.length; i++) {
            if (initialAllowlist[i] == address(0)) revert ZeroAddress();
            isAllowlisted[initialAllowlist[i]] = true;
            emit AllowlistSet(initialAllowlist[i], true);
        }
    }

    /// @notice Creates a new basket from allow-listed Stock Tokens.
    /// @param name The basket token name.
    /// @param symbol The basket token symbol.
    /// @param tokens The constituent tokens, from 2 to 10, with no duplicates.
    /// @param weights The target weight of each constituent, summing to 10,000 basis points.
    /// @param unitAmounts The amount of each constituent backing one whole unit.
    /// @return basket The new basket address.
    function createBasket(
        string calldata name,
        string calldata symbol,
        address[] calldata tokens,
        uint16[] calldata weights,
        uint256[] calldata unitAmounts
    ) external nonReentrant returns (address basket) {
        if (bytes(name).length == 0 || bytes(symbol).length == 0) revert InvalidBasket();
        _validateBasket(tokens, weights, unitAmounts);
        basket = Clones.clone(basketImplementation);
        isBasket[basket] = true;
        baskets.push(basket);
        _initializeBasket(basket, name, symbol, tokens, weights, unitAmounts);
        emit BasketCreated(msg.sender, basket);
    }

    /// @notice Validates basket parameters.
    /// @param tokens The constituent tokens.
    /// @param weights The target weight of each constituent, in basis points.
    /// @param unitAmounts The amount of each constituent backing one whole unit.
    function _validateBasket(address[] calldata tokens, uint16[] calldata weights, uint256[] calldata unitAmounts)
        internal
        view
    {
        uint256 count = tokens.length;
        if (count < MIN_CONSTITUENTS || count > MAX_CONSTITUENTS) revert InvalidBasket();
        if (weights.length != count || unitAmounts.length != count) revert InvalidBasket();
        uint256 weightSum = 0;
        for (uint256 i = 0; i < count; i++) {
            if (tokens[i] == address(0) || unitAmounts[i] == 0) revert InvalidBasket();
            if (!isAllowlisted[tokens[i]]) revert InvalidBasket();
            weightSum += weights[i];
            for (uint256 j = i + 1; j < count; j++) {
                if (tokens[i] == tokens[j]) revert InvalidBasket();
            }
        }
        if (weightSum != BPS_DENOMINATOR) revert InvalidBasket();
    }

    /// @notice Initializes a basket clone with the current factory settings.
    /// @param basket The basket clone address.
    /// @param name The basket token name.
    /// @param symbol The basket token symbol.
    /// @param tokens The constituent tokens.
    /// @param weights The target weight of each constituent, in basis points.
    /// @param unitAmounts The amount of each constituent backing one whole unit.
    function _initializeBasket(
        address basket,
        string calldata name,
        string calldata symbol,
        address[] calldata tokens,
        uint16[] calldata weights,
        uint256[] calldata unitAmounts
    ) internal {
        SheafBasket.InitParams memory params;
        params.name = name;
        params.symbol = symbol;
        params.tokens = tokens;
        params.weights = weights;
        params.unitAmounts = unitAmounts;
        params.mintFeeBps = mintFeeBps;
        params.feeRecipient = feeRecipient;
        params.factory = address(this);
        SheafBasket(basket).initialize(params);
    }

    /// @notice Returns the number of baskets created.
    /// @return The basket count.
    function basketCount() external view returns (uint256) {
        return baskets.length;
    }

    /// @notice Sets whether a token is on the allow-list. Owner only.
    /// @param token The token.
    /// @param allowed The new allow-list flag.
    function setAllowlisted(address token, bool allowed) external onlyOwner {
        if (token == address(0)) revert ZeroAddress();
        isAllowlisted[token] = allowed;
        emit AllowlistSet(token, allowed);
    }

    /// @notice Sets the mint fee for new baskets. Owner only.
    /// @param mintFeeBps_ The new mint fee in basis points.
    function setMintFeeBps(uint16 mintFeeBps_) external onlyOwner {
        if (mintFeeBps_ > MAX_MINT_FEE_BPS) revert FeeAboveCap();
        mintFeeBps = mintFeeBps_;
        emit MintFeeSet(mintFeeBps_);
    }

    /// @notice Sets the fee recipient for new baskets. Owner only.
    /// @param feeRecipient_ The new fee recipient.
    function setFeeRecipient(address feeRecipient_) external onlyOwner {
        if (feeRecipient_ == address(0)) revert ZeroAddress();
        feeRecipient = feeRecipient_;
        emit FeeRecipientSet(feeRecipient_);
    }
}
