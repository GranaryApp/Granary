// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title Interfaces
/// @notice Minimal cross-contract interfaces used by the Granary contracts.
/// @dev Keeping these interfaces in one file avoids circular imports between
///      the factory, Silos, strategies, and the yield reserve.

/// @notice Minimal view of a Silo used by strategies and the yield reserve.
interface ISilo {
    /// @notice Returns the Silo owner.
    /// @return The owner address.
    function owner() external view returns (address);

    /// @notice Returns the Silo deposit asset.
    /// @return The asset token address.
    function asset() external view returns (address);

    /// @notice Returns the factory that created this Silo.
    /// @return The factory address.
    function factory() external view returns (address);
}

/// @notice Minimal view of the Granary factory used by Silos and strategies.
interface IGranaryFactory {
    /// @notice Returns whether an address is a Silo created by this factory.
    /// @param silo The address to check.
    /// @return True when the address is a registered Silo.
    function isSilo(address silo) external view returns (bool);

    /// @notice Returns the current executor address.
    /// @return The executor address.
    function executor() external view returns (address);

    /// @notice Returns the yield reserve address.
    /// @return The yield reserve address.
    function yieldReserve() external view returns (address);

    /// @notice Returns whether new deposits and deployments are paused.
    /// @return True when deposits and deployments are paused.
    function depositsPaused() external view returns (bool);

    /// @notice Returns whether a strategy may be used by a risk profile.
    /// @param profileId The risk profile identifier.
    /// @param strategy The strategy address.
    /// @return True when the strategy is approved for the profile.
    function isStrategyApprovedForProfile(uint8 profileId, address strategy) external view returns (bool);

    /// @notice Returns the maximum weight of one strategy for a risk profile.
    /// @param profileId The risk profile identifier.
    /// @param strategy The strategy address.
    /// @return The maximum weight in basis points of Silo principal.
    function strategyMaxWeightBps(uint8 profileId, address strategy) external view returns (uint16);

    /// @notice Returns the minimum deposit for an asset.
    /// @param asset The asset token address.
    /// @return The minimum deposit amount.
    function minDeposit(address asset) external view returns (uint256);

    /// @notice Records a Silo deposit against the global caps. Silos only.
    /// @param asset The deposited asset.
    /// @param amount The deposited amount.
    function recordDeposit(address asset, uint256 amount) external;

    /// @notice Records a Silo withdrawal against the global caps. Silos only.
    /// @param asset The withdrawn asset.
    /// @param amount The withdrawn amount.
    function recordWithdraw(address asset, uint256 amount) external;

    /// @notice Records strategy earnings folded into Silo principal. Silos only.
    /// @dev Earnings increase tracked principal without a cap check so that a
    ///      recall can never be blocked by a deposit cap.
    /// @param asset The asset the earnings are denominated in.
    /// @param amount The earnings amount.
    function recordEarnings(address asset, uint256 amount) external;

    /// @notice Returns the per-Silo principal cap for an asset. Zero means no cap.
    /// @param asset The asset token address.
    /// @return The per-Silo cap amount.
    function siloCap(address asset) external view returns (uint256);
}

/// @notice Minimal view of the yield reserve used by Silos.
interface IYieldReserve {
    /// @notice Reserves funded yield for the calling Silo.
    /// @param amount The amount to reserve.
    function credit(uint256 amount) external;

    /// @notice Pays the full reserved amount of the calling Silo to its owner.
    /// @param owner The Silo owner that receives the payout.
    /// @param amount The full reserved amount to pay out.
    function payout(address owner, uint256 amount) external;

    /// @notice Returns the reserved amount for a Silo.
    /// @param silo The Silo to query.
    /// @return The reserved amount.
    function reserved(address silo) external view returns (uint256);

    /// @notice Returns the unreserved funded balance for an asset.
    /// @param asset The asset token address.
    /// @return The available amount.
    function available(address asset) external view returns (uint256);
}

/// @notice Wrapped Ether interface for wrapping and unwrapping native ETH.
interface IWETH {
    /// @notice Wraps native ETH into WETH.
    function deposit() external payable;

    /// @notice Unwraps WETH into native ETH.
    /// @param amount The amount to unwrap.
    function withdraw(uint256 amount) external;
}

/// @notice Minimal Uniswap V3 pool interface used by the TWAP oracle and the liquidity strategy.
interface IUniswapV3Pool {
    /// @notice Returns the first token of the pool.
    /// @return The token0 address.
    function token0() external view returns (address);

    /// @notice Returns the second token of the pool.
    /// @return The token1 address.
    function token1() external view returns (address);

    /// @notice Returns the pool fee tier.
    /// @return The fee in hundredths of a basis point.
    function fee() external view returns (uint24);

    /// @notice Returns the current pool state.
    /// @return sqrtPriceX96 The current square root price.
    /// @return tick The current tick.
    /// @return observationIndex The latest observation index.
    /// @return observationCardinality The current observation cardinality.
    /// @return observationCardinalityNext The next observation cardinality.
    /// @return feeProtocol The protocol fee setting.
    /// @return unlocked Whether the pool is unlocked.
    function slot0()
        external
        view
        returns (
            uint160 sqrtPriceX96,
            int24 tick,
            uint16 observationIndex,
            uint16 observationCardinality,
            uint16 observationCardinalityNext,
            uint8 feeProtocol,
            bool unlocked
        );

    /// @notice Returns cumulative tick values for the given lookback times.
    /// @param secondsAgos The lookback times in seconds.
    /// @return tickCumulatives The cumulative tick values.
    /// @return secondsPerLiquidityCumulativeX128s The cumulative liquidity values.
    function observe(uint32[] calldata secondsAgos)
        external
        view
        returns (int56[] memory tickCumulatives, uint160[] memory secondsPerLiquidityCumulativeX128s);
}

/// @notice Minimal Uniswap V3 position manager interface used by the liquidity strategy.
interface INonfungiblePositionManager {
    /// @notice Parameters for minting a new liquidity position.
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

    /// @notice Parameters for adding liquidity to an existing position.
    struct IncreaseLiquidityParams {
        uint256 tokenId;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    /// @notice Parameters for removing liquidity from a position.
    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    /// @notice Parameters for collecting tokens owed to a position.
    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }

    /// @notice Mints a new liquidity position.
    /// @param params The mint parameters.
    /// @return tokenId The new position identifier.
    /// @return liquidity The liquidity minted.
    /// @return amount0 The token0 amount used.
    /// @return amount1 The token1 amount used.
    function mint(MintParams calldata params)
        external
        payable
        returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1);

    /// @notice Adds liquidity to an existing position.
    /// @param params The increase parameters.
    /// @return liquidity The liquidity added.
    /// @return amount0 The token0 amount used.
    /// @return amount1 The token1 amount used.
    function increaseLiquidity(IncreaseLiquidityParams calldata params)
        external
        payable
        returns (uint128 liquidity, uint256 amount0, uint256 amount1);

    /// @notice Removes liquidity from a position.
    /// @param params The decrease parameters.
    /// @return amount0 The token0 amount owed.
    /// @return amount1 The token1 amount owed.
    function decreaseLiquidity(DecreaseLiquidityParams calldata params)
        external
        payable
        returns (uint256 amount0, uint256 amount1);

    /// @notice Collects tokens owed to a position.
    /// @param params The collect parameters.
    /// @return amount0 The token0 amount collected.
    /// @return amount1 The token1 amount collected.
    function collect(CollectParams calldata params) external payable returns (uint256 amount0, uint256 amount1);

    /// @notice Returns the state of a position.
    /// @param tokenId The position identifier.
    /// @return nonce The permit nonce.
    /// @return operator The approved operator.
    /// @return token0 The first token.
    /// @return token1 The second token.
    /// @return fee The fee tier.
    /// @return tickLower The lower tick.
    /// @return tickUpper The upper tick.
    /// @return liquidity The position liquidity.
    /// @return feeGrowthInside0LastX128 The last fee growth for token0.
    /// @return feeGrowthInside1LastX128 The last fee growth for token1.
    /// @return tokensOwed0 The token0 amount owed.
    /// @return tokensOwed1 The token1 amount owed.
    function positions(uint256 tokenId)
        external
        view
        returns (
            uint96 nonce,
            address operator,
            address token0,
            address token1,
            uint24 fee,
            int24 tickLower,
            int24 tickUpper,
            uint128 liquidity,
            uint256 feeGrowthInside0LastX128,
            uint256 feeGrowthInside1LastX128,
            uint128 tokensOwed0,
            uint128 tokensOwed1
        );
}

/// @notice Minimal SwapRouter02 interface used by the liquidity strategy.
interface ISwapRouter02 {
    /// @notice Parameters for a single-pool exact-input swap.
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }

    /// @notice Swaps an exact input amount through a single pool.
    /// @param params The swap parameters.
    /// @return amountOut The output amount received.
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}
