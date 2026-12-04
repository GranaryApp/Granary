// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {
    IGranaryFactory,
    ISilo,
    IUniswapV3Pool,
    INonfungiblePositionManager,
    ISwapRouter02
} from "../interfaces/Interfaces.sol";
import {IStrategy} from "./IStrategy.sol";
import {TwapOracle} from "../oracles/TwapOracle.sol";

/// @title TickMath
/// @notice Converts between Uniswap V3 ticks and square root prices.
/// @dev Standard tick-to-price conversion used only to estimate position
///      amounts for slippage minimums and balance display. Estimates never
///      decide how many assets a Silo owns; actual movements are measured by
///      balance difference.
library TickMath {
    /// @notice Thrown when a tick is outside the supported range.
    error TickOutOfRange();

    /// @notice The minimum tick.
    int24 internal constant MIN_TICK = -887272;

    /// @notice The maximum tick.
    int24 internal constant MAX_TICK = 887272;

    /// @notice Returns the square root price for a tick.
    /// @param tick The tick.
    /// @return sqrtPriceX96 The square root price in Q64.96 format.
    function getSqrtRatioAtTick(int24 tick) internal pure returns (uint160 sqrtPriceX96) {
        // forge-lint: disable-next-line(unsafe-typecast)
        uint256 absTick = tick < 0 ? uint256(-int256(tick)) : uint256(int256(tick));
        // forge-lint: disable-next-line(unsafe-typecast)
        if (absTick > uint256(int256(MAX_TICK))) revert TickOutOfRange();
        uint256 ratio = absTick & 0x1 != 0 ? 0xfffcb933bd6fad37aa2d162d1a594001 : 0x100000000000000000000000000000000;
        if (absTick & 0x2 != 0) ratio = (ratio * 0xfff97272373d413259a46990580e213a) >> 128;
        if (absTick & 0x4 != 0) ratio = (ratio * 0xfff2e50f5f656932ef12357cf3c7fdcc) >> 128;
        if (absTick & 0x8 != 0) ratio = (ratio * 0xffe5caca7e10e4e61c3624eaa0941cd0) >> 128;
        if (absTick & 0x10 != 0) ratio = (ratio * 0xffcb9843d60f6159c9db58835c926644) >> 128;
        if (absTick & 0x20 != 0) ratio = (ratio * 0xff973b41fa98c081472e6896dfb254c0) >> 128;
        if (absTick & 0x40 != 0) ratio = (ratio * 0xff2ea16466c96a3843ec78b326b52861) >> 128;
        if (absTick & 0x80 != 0) ratio = (ratio * 0xfe5dee046a99a2a811c461f1969c3053) >> 128;
        if (absTick & 0x100 != 0) ratio = (ratio * 0xfcbe86c7900a88aedcffc83b479aa3a4) >> 128;
        if (absTick & 0x200 != 0) ratio = (ratio * 0xf987a7253ac413176f2b074cf7815e54) >> 128;
        if (absTick & 0x400 != 0) ratio = (ratio * 0xf3392b0822b70005940c7a398e4b70f3) >> 128;
        if (absTick & 0x800 != 0) ratio = (ratio * 0xe7159475a2c29b7443b29c7fa6e889d9) >> 128;
        if (absTick & 0x1000 != 0) ratio = (ratio * 0xd097f3bdfd2022b8845ad8f792aa5825) >> 128;
        if (absTick & 0x2000 != 0) ratio = (ratio * 0xa9f746462d870fdf8a65dc1f90e061e5) >> 128;
        if (absTick & 0x4000 != 0) ratio = (ratio * 0x70d869a156d2a1b890bb3df62baf32f7) >> 128;
        if (absTick & 0x8000 != 0) ratio = (ratio * 0x31be135f97d08fd981231505542fcfa6) >> 128;
        if (absTick & 0x10000 != 0) ratio = (ratio * 0x9aa508b5b7a84e1c677de54f3e99bc9) >> 128;
        if (absTick & 0x20000 != 0) ratio = (ratio * 0x5d6af8dedb81196699c329225ee604) >> 128;
        if (absTick & 0x40000 != 0) ratio = (ratio * 0x2216e584f5fa1ea926041bedfe98) >> 128;
        if (absTick & 0x80000 != 0) ratio = (ratio * 0x48a170391f7dc42444e8fa2) >> 128;
        if (tick > 0) ratio = type(uint256).max / ratio;
        sqrtPriceX96 = uint160((ratio >> 32) + (ratio % (1 << 32) == 0 ? 0 : 1));
    }
}

/// @title LiquidityStrategy
/// @notice Provides concentrated liquidity to the WETH/USDG Uniswap V3 pool for USDG Silos.
/// @dev Every swap and mint is bounded by a 30-minute TWAP check, a per-window
///      volume cap, explicit slippage minimums derived from spot estimates, and
///      a deadline. Exits decrease liquidity and collect first, so they work
///      even when the position is out of range. When the TWAP is stale during
///      an exit, the WETH proceeds stay as a tracked leftover for the Silo and
///      the USDG proceeds are still returned. A slippage minimum is zero only
///      when the expected amount for that token is zero because the position
///      sits entirely on one side of the range. Approvals are exact amounts
///      and are reset to zero after every use. The position manager and router
///      are constructor parameters because their addresses must be verified
///      against official sources before deployment; the pool is the verified
///      anchor and its tokens and fee are checked in the constructor.
contract LiquidityStrategy is IStrategy, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The basis point denominator.
    uint256 public constant BPS_DENOMINATOR = 10_000;

    /// @notice The deadline window for pool interactions, in seconds.
    uint256 public constant DEADLINE_WINDOW = 300;

    /// @notice The volume cap window, in seconds.
    uint256 public constant VOLUME_WINDOW = 3600;

    /// @notice The Q96 fixed point denominator.
    uint256 internal constant Q96 = 1 << 96;

    /// @notice The asset accepted by this strategy. Always USDG.
    address public immutable assetToken;

    /// @notice The WETH address.
    address public immutable weth;

    /// @notice The Uniswap V3 pool.
    IUniswapV3Pool public immutable pool;

    /// @notice The SwapRouter02 used for swaps.
    ISwapRouter02 public immutable router;

    /// @notice The position manager used for liquidity positions.
    INonfungiblePositionManager public immutable positionManager;

    /// @notice The TWAP oracle used for the price guard.
    TwapOracle public immutable oracle;

    /// @notice The pool fee tier.
    uint24 public immutable fee;

    /// @notice The lower tick of every position.
    int24 public immutable tickLower;

    /// @notice The upper tick of every position.
    int24 public immutable tickUpper;

    /// @notice Whether USDG is token0 of the pool.
    bool public immutable usdgIsToken0;

    /// @notice The maximum allowed spot deviation from the TWAP, in ticks.
    uint24 public immutable maxDeviationTicks;

    /// @notice The maximum slippage tolerated on swaps and mints, in basis points.
    uint16 public immutable maxSlippageBps;

    /// @notice The maximum value, denominated in USDG, that may be swapped or minted per window.
    /// @dev Deposits already arrive in USDG. Exit swaps convert their WETH
    ///      amount to USDG value at the spot estimate before consuming the
    ///      cap, so both directions measure against the same unit and the cap
    ///      cannot be bypassed by mixing 6-decimal USDG with 18-decimal wei.
    uint256 public immutable volumeCapPerWindow;

    /// @notice The position identifier per Silo. Zero means no position yet.
    mapping(address silo => uint256 tokenId) public tokenIdPerSilo;

    /// @notice USDG left over per Silo after mints and exits.
    mapping(address silo => uint256 amount) public leftoverUsdgPerSilo;

    /// @notice WETH left over per Silo after mints and exits.
    mapping(address silo => uint256 amount) public leftoverWethPerSilo;

    /// @notice The start timestamp of the current volume window.
    uint256 public windowStart;

    /// @notice The volume consumed in the current window, denominated in USDG value.
    uint256 public windowVolume;

    /// @notice Emitted when a Silo deposits into the strategy.
    /// @param silo The Silo that deposited.
    /// @param amount The USDG amount accepted.
    /// @param tokenId The position identifier.
    event StrategyDeposited(address indexed silo, uint256 amount, uint256 tokenId);

    /// @notice Emitted when a Silo withdraws from the strategy.
    /// @param silo The Silo that withdrew.
    /// @param amount The USDG amount returned.
    event StrategyWithdrawn(address indexed silo, uint256 amount);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a zero amount is supplied where an amount is required.
    error ZeroAmount();

    /// @notice Thrown when the caller is not the Silo named in the call.
    error NotSiloCaller();

    /// @notice Thrown when the named Silo is not registered with its factory.
    error NotRegisteredSilo();

    /// @notice Thrown when the pool tokens or fee do not match the expected pair.
    error PoolMismatch();

    /// @notice Thrown when the tick range is invalid.
    error InvalidTickRange();

    /// @notice Thrown when the TWAP cannot be computed for the full window.
    error TwapStale();

    /// @notice Thrown when the spot price deviates from the TWAP beyond tolerance.
    error TwapDeviation();

    /// @notice Thrown when an action would exceed the per-window volume cap.
    error VolumeCapExceeded();

    /// @notice Thrown when a slippage minimum would be zero for a nonzero amount.
    error ZeroMinimum();

    /// @notice Creates the strategy for the verified WETH/USDG pool.
    /// @param usdg_ The USDG address.
    /// @param weth_ The WETH address.
    /// @param pool_ The Uniswap V3 WETH/USDG pool address.
    /// @param router_ The SwapRouter02 address.
    /// @param positionManager_ The position manager address.
    /// @param oracle_ The TWAP oracle address.
    /// @param tickLower_ The lower tick of every position.
    /// @param tickUpper_ The upper tick of every position.
    /// @param maxDeviationTicks_ The maximum spot deviation from the TWAP, in ticks.
    /// @param maxSlippageBps_ The maximum slippage in basis points.
    /// @param volumeCapPerWindow_ The maximum swapped or minted value per window, denominated in USDG.
    constructor(
        address usdg_,
        address weth_,
        address pool_,
        address router_,
        address positionManager_,
        address oracle_,
        int24 tickLower_,
        int24 tickUpper_,
        uint24 maxDeviationTicks_,
        uint16 maxSlippageBps_,
        uint256 volumeCapPerWindow_
    ) {
        if (
            usdg_ == address(0) || weth_ == address(0) || pool_ == address(0) || router_ == address(0)
                || positionManager_ == address(0) || oracle_ == address(0)
        ) {
            revert ZeroAddress();
        }
        if (tickLower_ >= tickUpper_ || tickLower_ < TickMath.MIN_TICK || tickUpper_ > TickMath.MAX_TICK) {
            revert InvalidTickRange();
        }
        IUniswapV3Pool poolContract = IUniswapV3Pool(pool_);
        address token0 = poolContract.token0();
        address token1 = poolContract.token1();
        bool usdgFirst = token0 == usdg_ && token1 == weth_;
        bool wethFirst = token0 == weth_ && token1 == usdg_;
        if (!usdgFirst && !wethFirst) revert PoolMismatch();
        if (poolContract.fee() != 100) revert PoolMismatch();
        assetToken = usdg_;
        weth = weth_;
        pool = poolContract;
        router = ISwapRouter02(router_);
        positionManager = INonfungiblePositionManager(positionManager_);
        oracle = TwapOracle(oracle_);
        fee = 100;
        tickLower = tickLower_;
        tickUpper = tickUpper_;
        usdgIsToken0 = usdgFirst;
        maxDeviationTicks = maxDeviationTicks_;
        maxSlippageBps = maxSlippageBps_;
        volumeCapPerWindow = volumeCapPerWindow_;
        windowStart = block.timestamp;
    }

    /// @notice Returns the asset this strategy accepts from Silos.
    /// @return The asset token address.
    function asset() external view returns (address) {
        return assetToken;
    }

    /// @notice Deposits Silo USDG, swaps half to WETH, and mints or increases liquidity.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of USDG to deposit.
    /// @return accepted The amount actually accepted by the strategy.
    function deposit(address silo, uint256 amount) external nonReentrant returns (uint256 accepted) {
        _checkSilo(silo);
        if (amount == 0) revert ZeroAmount();
        _requireTwap();
        _consumeVolume(amount);
        IERC20 usdg = IERC20(assetToken);
        uint256 balanceBefore = usdg.balanceOf(address(this));
        // slither-disable-next-line arbitrary-send-erc20,reentrancy-balance
        usdg.safeTransferFrom(silo, address(this), amount);
        uint256 received = usdg.balanceOf(address(this)) - balanceBefore;
        if (received == 0) revert ZeroAmount();
        uint256 swapAmount = received / 2;
        uint256 wethReceived = 0;
        if (swapAmount > 0) {
            wethReceived = _swap(assetToken, weth, swapAmount);
        }
        uint256 usdgForLp = received - swapAmount;
        (uint256 usedUsdg, uint256 usedWeth) = _addLiquidity(silo, usdgForLp, wethReceived);
        leftoverUsdgPerSilo[silo] += usdgForLp - usedUsdg;
        leftoverWethPerSilo[silo] += wethReceived - usedWeth;
        emit StrategyDeposited(silo, received, tokenIdPerSilo[silo]);
        return received;
    }

    /// @notice Withdraws Silo funds back to the Silo in USDG terms.
    /// @dev When the requested amount covers the full estimated position value,
    ///      the full position is exited. Otherwise a proportional share of
    ///      liquidity is removed. Fees collected during the exit are returned
    ///      with the proceeds.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of USDG requested.
    /// @return returned The amount actually returned to the Silo.
    function withdraw(address silo, uint256 amount) external nonReentrant returns (uint256 returned) {
        _checkSilo(silo);
        if (amount == 0) revert ZeroAmount();
        uint256 totalValue = balanceOf(silo);
        if (totalValue == 0) return 0;
        if (amount >= totalValue) {
            return _exit(silo, type(uint128).max);
        }
        uint256 tokenId = tokenIdPerSilo[silo];
        uint128 liquidity = 0;
        if (tokenId != 0) {
            (,,,,,,, liquidity,,,,) = positionManager.positions(tokenId);
        }
        uint128 toRemove = uint128(Math.mulDiv(uint256(liquidity), amount, totalValue));
        if (toRemove == 0 && liquidity > 0) toRemove = 1;
        return _exit(silo, toRemove);
    }

    /// @notice Withdraws the full Silo position back to the Silo in USDG terms.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @return returned The amount actually returned to the Silo.
    function withdrawAll(address silo) external nonReentrant returns (uint256 returned) {
        _checkSilo(silo);
        return _exit(silo, type(uint128).max);
    }

    /// @notice Returns the estimated value of a Silo position in USDG terms.
    /// @dev This is a spot-based estimate for display and proportional exits. It
    ///      never decides ownership. Actual returned amounts are measured by
    ///      balance difference during exits.
    /// @param silo The Silo to query.
    /// @return The estimated Silo balance held by this strategy.
    function balanceOf(address silo) public view returns (uint256) {
        uint256 value = leftoverUsdgPerSilo[silo];
        uint256 wethLeft = leftoverWethPerSilo[silo];
        if (wethLeft > 0) {
            value += _estimateOut(weth, wethLeft);
        }
        uint256 tokenId = tokenIdPerSilo[silo];
        if (tokenId == 0) return value;
        (,,,,,,, uint128 liquidity,,, uint128 owed0, uint128 owed1) = positionManager.positions(tokenId);
        (uint256 amount0, uint256 amount1) = _amountsForLiquidity(liquidity);
        amount0 += owed0;
        amount1 += owed1;
        if (usdgIsToken0) {
            value += amount0;
            if (amount1 > 0) value += _estimateOut(weth, amount1);
        } else {
            value += amount1;
            if (amount0 > 0) value += _estimateOut(weth, amount0);
        }
        return value;
    }

    /// @notice Exits liquidity for a Silo and returns USDG proceeds to the Silo.
    /// @param silo The Silo that owns the funds.
    /// @param liquidityToRemove The liquidity to remove. The maximum value removes all.
    /// @return returned The USDG amount actually returned to the Silo.
    function _exit(address silo, uint128 liquidityToRemove) internal returns (uint256 returned) {
        IERC20 usdg = IERC20(assetToken);
        IERC20 wethToken = IERC20(weth);
        uint256 tokenId = tokenIdPerSilo[silo];
        uint256 usdgBefore = usdg.balanceOf(address(this));
        uint256 wethBefore = wethToken.balanceOf(address(this));
        if (tokenId != 0) {
            (,,,,,,, uint128 liquidity,,,,) = positionManager.positions(tokenId);
            uint128 toRemove = liquidityToRemove > liquidity ? liquidity : liquidityToRemove;
            if (toRemove > 0) {
                (uint256 expected0, uint256 expected1) = _amountsForLiquidity(toRemove);
                // slither-disable-next-line reentrancy-eth
                positionManager.decreaseLiquidity(
                    INonfungiblePositionManager.DecreaseLiquidityParams({
                        tokenId: tokenId,
                        liquidity: toRemove,
                        amount0Min: _minimum(expected0),
                        amount1Min: _minimum(expected1),
                        deadline: block.timestamp + DEADLINE_WINDOW
                    })
                );
            }
            positionManager.collect(
                INonfungiblePositionManager.CollectParams({
                    tokenId: tokenId,
                    recipient: address(this),
                    amount0Max: type(uint128).max,
                    amount1Max: type(uint128).max
                })
            );
        }
        uint256 usdgProceeds = usdg.balanceOf(address(this)) - usdgBefore;
        uint256 wethProceeds = wethToken.balanceOf(address(this)) - wethBefore;
        uint256 wethToSwap = wethProceeds + leftoverWethPerSilo[silo];
        uint256 usdgFromSwap = 0;
        if (wethToSwap > 0 && _twapFresh()) {
            // The cap is denominated in USDG value, so the WETH amount is
            // converted at the same spot estimate used for slippage minimums
            // before it is compared against the cap. A zero estimate (no
            // usable price) keeps the WETH as leftover instead of swapping.
            uint256 wethValue = _usdgValueOfWeth(wethToSwap);
            if (wethValue > 0 && _tryConsumeVolume(wethValue)) {
                usdgFromSwap = _swap(weth, assetToken, wethToSwap);
                leftoverWethPerSilo[silo] = 0;
            } else {
                leftoverWethPerSilo[silo] = wethToSwap;
            }
        } else {
            leftoverWethPerSilo[silo] = wethToSwap;
        }
        uint256 totalUsdg = usdgProceeds + usdgFromSwap + leftoverUsdgPerSilo[silo];
        leftoverUsdgPerSilo[silo] = 0;
        if (totalUsdg > 0) {
            usdg.safeTransfer(silo, totalUsdg);
        }
        emit StrategyWithdrawn(silo, totalUsdg);
        return totalUsdg;
    }

    /// @notice Adds liquidity for a Silo, minting a position on first use.
    /// @param silo The Silo that owns the funds.
    /// @param usdgAmount The USDG amount offered.
    /// @param wethAmount The WETH amount offered.
    /// @return usedUsdg The USDG amount actually used.
    /// @return usedWeth The WETH amount actually used.
    function _addLiquidity(address silo, uint256 usdgAmount, uint256 wethAmount)
        internal
        returns (uint256 usedUsdg, uint256 usedWeth)
    {
        uint256 amount0Desired = usdgIsToken0 ? usdgAmount : wethAmount;
        uint256 amount1Desired = usdgIsToken0 ? wethAmount : usdgAmount;
        IERC20(assetToken).forceApprove(address(positionManager), usdgAmount);
        IERC20(weth).forceApprove(address(positionManager), wethAmount);
        uint256 used0;
        uint256 used1;
        if (tokenIdPerSilo[silo] == 0) {
            (used0, used1) = _mintPosition(silo, amount0Desired, amount1Desired);
        } else {
            (used0, used1) = _increasePosition(silo, amount0Desired, amount1Desired);
        }
        IERC20(assetToken).forceApprove(address(positionManager), 0);
        IERC20(weth).forceApprove(address(positionManager), 0);
        (usedUsdg, usedWeth) = usdgIsToken0 ? (used0, used1) : (used1, used0);
    }

    /// @notice Mints a new liquidity position for a Silo.
    /// @param silo The Silo that owns the funds.
    /// @param amount0Desired The token0 amount offered.
    /// @param amount1Desired The token1 amount offered.
    /// @return used0 The token0 amount actually used.
    /// @return used1 The token1 amount actually used.
    function _mintPosition(address silo, uint256 amount0Desired, uint256 amount1Desired)
        internal
        returns (uint256 used0, uint256 used1)
    {
        INonfungiblePositionManager.MintParams memory params;
        params.token0 = usdgIsToken0 ? assetToken : weth;
        params.token1 = usdgIsToken0 ? weth : assetToken;
        params.fee = fee;
        params.tickLower = tickLower;
        params.tickUpper = tickUpper;
        params.amount0Desired = amount0Desired;
        params.amount1Desired = amount1Desired;
        params.amount0Min = _minimum(amount0Desired);
        params.amount1Min = _minimum(amount1Desired);
        params.recipient = address(this);
        params.deadline = block.timestamp + DEADLINE_WINDOW;
        (uint256 newTokenId,, uint256 amount0, uint256 amount1) = positionManager.mint(params);
        // The token id only exists once the mint returns, so this assignment
        // must follow the external call. Reentry during the mint is blocked
        // by the nonReentrant guard on every public entry point.
        tokenIdPerSilo[silo] = newTokenId;
        return (amount0, amount1);
    }

    /// @notice Adds liquidity to the existing position of a Silo.
    /// @param silo The Silo that owns the funds.
    /// @param amount0Desired The token0 amount offered.
    /// @param amount1Desired The token1 amount offered.
    /// @return used0 The token0 amount actually used.
    /// @return used1 The token1 amount actually used.
    function _increasePosition(address silo, uint256 amount0Desired, uint256 amount1Desired)
        internal
        returns (uint256 used0, uint256 used1)
    {
        INonfungiblePositionManager.IncreaseLiquidityParams memory params;
        params.tokenId = tokenIdPerSilo[silo];
        params.amount0Desired = amount0Desired;
        params.amount1Desired = amount1Desired;
        params.amount0Min = _minimum(amount0Desired);
        params.amount1Min = _minimum(amount1Desired);
        params.deadline = block.timestamp + DEADLINE_WINDOW;
        (, uint256 amount0, uint256 amount1) = positionManager.increaseLiquidity(params);
        return (amount0, amount1);
    }

    /// @notice Swaps through the router with a TWAP-bounded slippage minimum.
    /// @param tokenIn The input token.
    /// @param tokenOut The output token.
    /// @param amountIn The input amount.
    /// @return amountOut The output amount actually received.
    function _swap(address tokenIn, address tokenOut, uint256 amountIn) internal returns (uint256 amountOut) {
        uint256 minimum = _minimum(_estimateOut(tokenIn, amountIn));
        if (minimum == 0) revert ZeroMinimum();
        IERC20 outToken = IERC20(tokenOut);
        uint256 balanceBefore = outToken.balanceOf(address(this));
        IERC20(tokenIn).forceApprove(address(router), amountIn);
        router.exactInputSingle(
            ISwapRouter02.ExactInputSingleParams({
                tokenIn: tokenIn,
                tokenOut: tokenOut,
                fee: fee,
                recipient: address(this),
                amountIn: amountIn,
                amountOutMinimum: minimum,
                sqrtPriceLimitX96: 0
            })
        );
        IERC20(tokenIn).forceApprove(address(router), 0);
        amountOut = outToken.balanceOf(address(this)) - balanceBefore;
    }

    /// @notice Estimates a swap output at the current spot price.
    /// @dev Used only to derive slippage minimums and balance estimates.
    /// @param tokenIn The input token.
    /// @param amountIn The input amount.
    /// @return The estimated output amount.
    function _estimateOut(address tokenIn, uint256 amountIn) internal view returns (uint256) {
        (uint160 sqrtPriceX96,,,,,,) = pool.slot0();
        if (sqrtPriceX96 == 0 || amountIn == 0) return 0;
        bool inIsToken0 = (tokenIn == assetToken) == usdgIsToken0;
        if (inIsToken0) {
            uint256 firstStep = Math.mulDiv(amountIn, uint256(sqrtPriceX96), Q96);
            return Math.mulDiv(firstStep, uint256(sqrtPriceX96), Q96);
        }
        uint256 secondStep = Math.mulDiv(amountIn, Q96, uint256(sqrtPriceX96));
        return Math.mulDiv(secondStep, Q96, uint256(sqrtPriceX96));
    }

    /// @notice Estimates the token amounts for a liquidity value at the spot price.
    /// @param liquidity The liquidity value.
    /// @return amount0 The estimated token0 amount.
    /// @return amount1 The estimated token1 amount.
    function _amountsForLiquidity(uint128 liquidity) internal view returns (uint256 amount0, uint256 amount1) {
        if (liquidity == 0) return (0, 0);
        (uint160 sqrtPriceX96,,,,,,) = pool.slot0();
        uint160 sqrtLower = TickMath.getSqrtRatioAtTick(tickLower);
        uint160 sqrtUpper = TickMath.getSqrtRatioAtTick(tickUpper);
        if (sqrtPriceX96 <= sqrtLower) {
            amount0 = _amount0ForLiquidity(sqrtLower, sqrtUpper, liquidity);
        } else if (sqrtPriceX96 < sqrtUpper) {
            amount0 = _amount0ForLiquidity(sqrtPriceX96, sqrtUpper, liquidity);
            amount1 = _amount1ForLiquidity(sqrtLower, sqrtPriceX96, liquidity);
        } else {
            amount1 = _amount1ForLiquidity(sqrtLower, sqrtUpper, liquidity);
        }
    }

    /// @notice Returns the token0 amount for liquidity between two prices.
    /// @param sqrtA The lower square root price.
    /// @param sqrtB The upper square root price.
    /// @param liquidity The liquidity value.
    /// @return The token0 amount.
    function _amount0ForLiquidity(uint160 sqrtA, uint160 sqrtB, uint128 liquidity) internal pure returns (uint256) {
        if (sqrtA > sqrtB) (sqrtA, sqrtB) = (sqrtB, sqrtA);
        return Math.mulDiv(uint256(liquidity) << 96, uint256(sqrtB) - uint256(sqrtA), uint256(sqrtB)) / uint256(sqrtA);
    }

    /// @notice Returns the token1 amount for liquidity between two prices.
    /// @param sqrtA The lower square root price.
    /// @param sqrtB The upper square root price.
    /// @param liquidity The liquidity value.
    /// @return The token1 amount.
    function _amount1ForLiquidity(uint160 sqrtA, uint160 sqrtB, uint128 liquidity) internal pure returns (uint256) {
        if (sqrtA > sqrtB) (sqrtA, sqrtB) = (sqrtB, sqrtA);
        return Math.mulDiv(uint256(liquidity), uint256(sqrtB) - uint256(sqrtA), Q96);
    }

    /// @notice Applies the slippage tolerance to an expected amount.
    /// @dev Returns zero only when the expected amount is zero. Otherwise the
    ///      result is at least one.
    /// @param expected The expected amount.
    /// @return The minimum acceptable amount.
    function _minimum(uint256 expected) internal view returns (uint256) {
        if (expected == 0) return 0;
        uint256 minimum = (expected * (BPS_DENOMINATOR - maxSlippageBps)) / BPS_DENOMINATOR;
        return minimum == 0 ? 1 : minimum;
    }

    /// @notice Reverts unless the spot price is within TWAP tolerance.
    function _requireTwap() internal view {
        (bool withinTolerance, bool stale) = oracle.isSpotWithinTwap(maxDeviationTicks);
        if (stale) revert TwapStale();
        if (!withinTolerance) revert TwapDeviation();
    }

    /// @notice Returns whether the TWAP is fresh and the spot price is within tolerance.
    /// @return True when swaps may proceed.
    function _twapFresh() internal view returns (bool) {
        (bool withinTolerance, bool stale) = oracle.isSpotWithinTwap(maxDeviationTicks);
        return withinTolerance && !stale;
    }

    /// @notice Returns the USDG value of a WETH amount at the current spot price.
    /// @dev Uses the same spot estimate that derives the slippage minimums, so
    ///      the volume cap measures deposits and exit swaps in one unit.
    /// @param wethAmount The WETH amount in wei.
    /// @return The estimated USDG value.
    function _usdgValueOfWeth(uint256 wethAmount) internal view returns (uint256) {
        return _estimateOut(weth, wethAmount);
    }

    /// @notice Consumes volume from the current window, reverting past the cap.
    /// @param amount The USDG-denominated value to consume.
    function _consumeVolume(uint256 amount) internal {
        if (!_tryConsumeVolume(amount)) revert VolumeCapExceeded();
    }

    /// @notice Tries to consume volume from the current window.
    /// @param amount The USDG-denominated value to consume.
    /// @return True when the volume was consumed.
    function _tryConsumeVolume(uint256 amount) internal returns (bool) {
        if (block.timestamp >= windowStart + VOLUME_WINDOW) {
            windowStart = block.timestamp;
            windowVolume = 0;
        }
        if (windowVolume + amount > volumeCapPerWindow) return false;
        windowVolume += amount;
        return true;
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
