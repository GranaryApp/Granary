// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC4626} from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IStrategy} from "../../src/strategies/IStrategy.sol";
import {IGranaryFactory, ISilo} from "../../src/interfaces/Interfaces.sol";

/// @notice Mintable ERC20 mock with pause and blocklist switches for tests.
contract MockERC20 is ERC20 {
    uint8 private immutable _decimals;
    bool public paused;
    mapping(address account => bool blocked) public blocked;

    error TokenPaused();
    error AddressBlocked();

    constructor(string memory name_, string memory symbol_, uint8 decimals_) ERC20(name_, symbol_) {
        _decimals = decimals_;
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function setPaused(bool paused_) external {
        paused = paused_;
    }

    function setBlocked(address account, bool blocked_) external {
        blocked[account] = blocked_;
    }

    function _update(address from, address to, uint256 value) internal override {
        if (paused && from != address(0)) revert TokenPaused();
        if (blocked[from] || blocked[to]) revert AddressBlocked();
        super._update(from, to, value);
    }
}

/// @notice WETH mock with wrapping and unwrapping.
contract MockWETH is ERC20 {
    constructor() ERC20("Wrapped Ether", "WETH") {}

    function deposit() external payable {
        _mint(msg.sender, msg.value);
    }

    function withdraw(uint256 amount) external {
        _burn(msg.sender, amount);
        (bool success,) = msg.sender.call{value: amount}("");
        require(success, "ETH send failed");
    }

    receive() external payable {}
}

/// @notice ERC-4626 vault mock. Donations raise the share price like yield.
contract MockVault is ERC4626 {
    using SafeERC20 for IERC20;

    constructor(IERC20 asset_) ERC20("Mock Vault", "mVAULT") ERC4626(asset_) {}

    function donate(uint256 amount) external {
        IERC20(asset()).safeTransferFrom(msg.sender, address(this), amount);
    }
}

/// @notice Simple strategy mock that holds funds and can return a configured fraction.
contract MockStrategy is IStrategy {
    using SafeERC20 for IERC20;

    address public immutable assetToken;
    uint256 public returnBps = 10_000;
    mapping(address silo => uint256 amount) public balances;

    error NotSiloCaller();
    error NotRegisteredSilo();

    constructor(address asset_) {
        assetToken = asset_;
    }

    function setReturnBps(uint256 returnBps_) external {
        returnBps = returnBps_;
    }

    function asset() external view returns (address) {
        return assetToken;
    }

    function deposit(address silo, uint256 amount) external returns (uint256 accepted) {
        _checkSilo(silo);
        IERC20 token = IERC20(assetToken);
        uint256 balanceBefore = token.balanceOf(address(this));
        token.safeTransferFrom(silo, address(this), amount);
        accepted = token.balanceOf(address(this)) - balanceBefore;
        balances[silo] += accepted;
    }

    function withdraw(address silo, uint256 amount) external returns (uint256 returned) {
        _checkSilo(silo);
        uint256 toReturn = amount > balances[silo] ? balances[silo] : amount;
        balances[silo] -= toReturn;
        returned = (toReturn * returnBps) / 10_000;
        IERC20(assetToken).safeTransfer(silo, returned);
    }

    function withdrawAll(address silo) external returns (uint256 returned) {
        _checkSilo(silo);
        uint256 toReturn = balances[silo];
        balances[silo] = 0;
        returned = (toReturn * returnBps) / 10_000;
        if (returned > 0) {
            IERC20(assetToken).safeTransfer(silo, returned);
        }
    }

    function balanceOf(address silo) external view returns (uint256) {
        return balances[silo];
    }

    function _checkSilo(address silo) internal view {
        if (msg.sender != silo) revert NotSiloCaller();
        address factory = ISilo(silo).factory();
        if (factory == address(0) || !IGranaryFactory(factory).isSilo(silo)) revert NotRegisteredSilo();
    }
}

/// @notice Uniswap V3 pool mock with settable spot and TWAP ticks.
contract MockPool {
    address public token0;
    address public token1;
    uint24 public fee;
    uint160 public sqrtPriceX96;
    int24 public spotTick;
    int24 public twapTick;
    bool public stale;

    error ObserveUnavailable();

    constructor(address token0_, address token1_, uint24 fee_, uint160 sqrtPriceX96_, int24 tick_) {
        token0 = token0_;
        token1 = token1_;
        fee = fee_;
        sqrtPriceX96 = sqrtPriceX96_;
        spotTick = tick_;
        twapTick = tick_;
    }

    function setSpotTick(int24 tick_) external {
        spotTick = tick_;
    }

    function setTwapTick(int24 tick_) external {
        twapTick = tick_;
    }

    function setSqrtPriceX96(uint160 sqrtPriceX96_) external {
        sqrtPriceX96 = sqrtPriceX96_;
    }

    function setStale(bool stale_) external {
        stale = stale_;
    }

    function slot0() external view returns (uint160, int24, uint16, uint16, uint16, uint8, bool) {
        return (sqrtPriceX96, spotTick, 0, 100, 100, 0, true);
    }

    function observe(uint32[] calldata secondsAgos)
        external
        view
        returns (int56[] memory tickCumulatives, uint160[] memory secondsPerLiquidityCumulativeX128s)
    {
        if (stale) revert ObserveUnavailable();
        tickCumulatives = new int56[](secondsAgos.length);
        secondsPerLiquidityCumulativeX128s = new uint160[](secondsAgos.length);
        for (uint256 i = 0; i < secondsAgos.length; i++) {
            // Cumulative value grows with elapsed time so that the difference
            // over any window equals twapTick times the window length.
            tickCumulatives[i] = int56(twapTick) * int56(uint56(1800 - secondsAgos[i]));
        }
    }
}

/// @notice Position manager mock that tracks amounts per position.
contract MockPositionManager {
    using SafeERC20 for IERC20;

    struct Position {
        address token0;
        address token1;
        uint128 liquidity;
        uint256 amount0;
        uint256 amount1;
        uint128 owed0;
        uint128 owed1;
    }

    uint256 public nextTokenId = 1;
    mapping(uint256 tokenId => Position) public storedPositions;

    struct MintParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }

    struct IncreaseLiquidityParams {
        uint256 tokenId;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }

    error BelowMinimum();
    error Expired();

    function mint(MintParams calldata params)
        external
        payable
        returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1)
    {
        if (block.timestamp > params.deadline) revert Expired();
        amount0 = params.amount0Desired;
        amount1 = params.amount1Desired;
        if (amount0 < params.amount0Min || amount1 < params.amount1Min) revert BelowMinimum();
        if (amount0 > 0) IERC20(params.token0).safeTransferFrom(msg.sender, address(this), amount0);
        if (amount1 > 0) IERC20(params.token1).safeTransferFrom(msg.sender, address(this), amount1);
        tokenId = nextTokenId++;
        // forge-lint: disable-next-line(unsafe-typecast)
        liquidity = uint128(amount0 + amount1);
        storedPositions[tokenId] = Position({
            token0: params.token0,
            token1: params.token1,
            liquidity: liquidity,
            amount0: amount0,
            amount1: amount1,
            owed0: 0,
            owed1: 0
        });
    }

    function increaseLiquidity(IncreaseLiquidityParams calldata params)
        external
        payable
        returns (uint128 liquidity, uint256 amount0, uint256 amount1)
    {
        if (block.timestamp > params.deadline) revert Expired();
        Position storage position = storedPositions[params.tokenId];
        amount0 = params.amount0Desired;
        amount1 = params.amount1Desired;
        if (amount0 < params.amount0Min || amount1 < params.amount1Min) revert BelowMinimum();
        if (amount0 > 0) IERC20(position.token0).safeTransferFrom(msg.sender, address(this), amount0);
        if (amount1 > 0) IERC20(position.token1).safeTransferFrom(msg.sender, address(this), amount1);
        // forge-lint: disable-next-line(unsafe-typecast)
        liquidity = uint128(amount0 + amount1);
        position.liquidity += liquidity;
        position.amount0 += amount0;
        position.amount1 += amount1;
    }

    function decreaseLiquidity(DecreaseLiquidityParams calldata params)
        external
        payable
        returns (uint256 amount0, uint256 amount1)
    {
        if (block.timestamp > params.deadline) revert Expired();
        Position storage position = storedPositions[params.tokenId];
        uint128 toRemove = params.liquidity > position.liquidity ? position.liquidity : params.liquidity;
        if (position.liquidity > 0 && toRemove > 0) {
            amount0 = (position.amount0 * toRemove) / position.liquidity;
            amount1 = (position.amount1 * toRemove) / position.liquidity;
            position.amount0 -= amount0;
            position.amount1 -= amount1;
            position.liquidity -= toRemove;
            // forge-lint: disable-next-line(unsafe-typecast)
            position.owed0 += uint128(amount0);
            // forge-lint: disable-next-line(unsafe-typecast)
            position.owed1 += uint128(amount1);
        }
        // Decrease minimums are not enforced by this mock because its liquidity
        // accounting is simplified. The production position manager enforces
        // the minimums passed by the strategy.
    }

    function collect(CollectParams calldata params) external payable returns (uint256 amount0, uint256 amount1) {
        Position storage position = storedPositions[params.tokenId];
        amount0 = position.owed0 > params.amount0Max ? params.amount0Max : position.owed0;
        amount1 = position.owed1 > params.amount1Max ? params.amount1Max : position.owed1;
        // forge-lint: disable-next-line(unsafe-typecast)
        position.owed0 -= uint128(amount0);
        // forge-lint: disable-next-line(unsafe-typecast)
        position.owed1 -= uint128(amount1);
        if (amount0 > 0) IERC20(position.token0).safeTransfer(params.recipient, amount0);
        if (amount1 > 0) IERC20(position.token1).safeTransfer(params.recipient, amount1);
    }

    function positions(uint256 tokenId)
        external
        view
        returns (uint96, address, address, address, uint24, int24, int24, uint128, uint256, uint256, uint128, uint128)
    {
        Position storage position = storedPositions[tokenId];
        return (
            0,
            address(0),
            position.token0,
            position.token1,
            100,
            -887272,
            887272,
            position.liquidity,
            0,
            0,
            position.owed0,
            position.owed1
        );
    }
}

/// @notice Swap router mock with a settable exchange rate.
contract MockSwapRouter {
    using SafeERC20 for IERC20;

    uint256 public rateNumerator = 1;
    uint256 public rateDenominator = 1;

    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }

    error BelowMinimum();

    function setRate(uint256 numerator, uint256 denominator) external {
        rateNumerator = numerator;
        rateDenominator = denominator;
    }

    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut) {
        IERC20(params.tokenIn).safeTransferFrom(msg.sender, address(this), params.amountIn);
        amountOut = (params.amountIn * rateNumerator) / rateDenominator;
        if (amountOut < params.amountOutMinimum) revert BelowMinimum();
        IERC20(params.tokenOut).safeTransfer(params.recipient, amountOut);
    }
}

/// @notice ERC20 mock that tries to reenter a target during transfers.
contract ReentrantToken is ERC20 {
    address public target;
    bytes public payload;
    bool public armed;
    bool public reentrySucceeded;

    constructor() ERC20("Reentrant Token", "REENT") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function arm(address target_, bytes calldata payload_) external {
        target = target_;
        payload = payload_;
        armed = true;
        reentrySucceeded = false;
    }

    function _update(address from, address to, uint256 value) internal override {
        super._update(from, to, value);
        if (armed && from != address(0) && to != address(0)) {
            armed = false;
            (bool success,) = target.call(payload);
            reentrySucceeded = success;
        }
    }
}

/// @notice Minimal Aave V3 aToken mock with scaled balances.
contract MockAToken {
    address public immutable underlying;
    mapping(address => uint256) public scaledBalances;

    constructor(address underlying_) {
        underlying = underlying_;
    }

    function UNDERLYING_ASSET_ADDRESS() external view returns (address) {
        return underlying;
    }

    function scaledBalanceOf(address user) external view returns (uint256) {
        return scaledBalances[user];
    }

    function mintScaled(address user, uint256 scaled) external {
        scaledBalances[user] += scaled;
    }

    function burnScaled(address user, uint256 scaled) external {
        scaledBalances[user] -= scaled;
    }
}

/// @notice Minimal Aave V3 Pool mock: supply/withdraw against a settable income index.
contract MockAavePool {
    using SafeERC20 for IERC20;

    uint256 public constant RAY = 1e27;
    IERC20 public immutable asset;
    MockAToken public immutable aToken;
    uint256 public index = RAY;

    constructor(IERC20 asset_, MockAToken aToken_) {
        asset = asset_;
        aToken = aToken_;
    }

    function setIndex(uint256 index_) external {
        index = index_;
    }

    function supply(address, uint256 amount, address onBehalfOf, uint16) external {
        asset.safeTransferFrom(msg.sender, address(this), amount);
        aToken.mintScaled(onBehalfOf, (amount * RAY) / index);
    }

    function withdraw(address, uint256 amount, address to) external returns (uint256) {
        uint256 scaled = (amount * RAY + index - 1) / index;
        aToken.burnScaled(msg.sender, scaled);
        asset.safeTransfer(to, amount);
        return amount;
    }

    function getReserveNormalizedIncome(address) external view returns (uint256) {
        return index;
    }
}
