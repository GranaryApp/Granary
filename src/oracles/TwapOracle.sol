// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IUniswapV3Pool} from "../interfaces/Interfaces.sol";

/// @title TwapOracle
/// @notice Reads a 1,800-second time-weighted average tick from a Uniswap V3 pool.
/// @dev When the pool cannot cover the full window, the oracle reports a stale
///      state instead of returning a guessed price. Callers must treat a stale
///      result as unusable for any price-sensitive action.
contract TwapOracle {
    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The TWAP window in seconds.
    uint32 public constant WINDOW = 1800;

    /// @notice The Uniswap V3 pool read by this oracle.
    IUniswapV3Pool public immutable pool;

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Creates the oracle for one pool.
    /// @param pool_ The Uniswap V3 pool address.
    constructor(address pool_) {
        if (pool_ == address(0)) revert ZeroAddress();
        pool = IUniswapV3Pool(pool_);
    }

    /// @notice Returns the time-weighted average tick over the full window.
    /// @return tick The average tick. Meaningful only when stale is false.
    /// @return stale True when the pool cannot cover the full window.
    function getTwapTick() external view returns (int24 tick, bool stale) {
        uint32[] memory secondsAgos = new uint32[](2);
        secondsAgos[0] = WINDOW;
        secondsAgos[1] = 0;
        try pool.observe(secondsAgos) returns (int56[] memory tickCumulatives, uint160[] memory) {
            int56 delta = tickCumulatives[1] - tickCumulatives[0];
            int56 average = delta / int56(uint56(WINDOW));
            // Round toward negative infinity for negative deltas, matching the
            // reference TWAP calculation so the average never overstates price.
            if (delta < 0 && (delta % int56(uint56(WINDOW)) != 0)) {
                average -= 1;
            }
            // forge-lint: disable-next-line(unsafe-typecast)
            tick = int24(average);
            stale = false;
        } catch {
            tick = 0;
            stale = true;
        }
    }

    /// @notice Returns the current spot tick of the pool.
    /// @return tick The current tick from the pool state.
    function getSpotTick() external view returns (int24 tick) {
        (, tick,,,,,) = pool.slot0();
    }

    /// @notice Checks whether the spot tick is within a tolerance of the TWAP tick.
    /// @param maxDeviationTicks The maximum allowed absolute tick difference.
    /// @return withinTolerance True when the spot tick is within tolerance and the TWAP is fresh.
    /// @return stale True when the TWAP cannot be computed for the full window.
    function isSpotWithinTwap(uint24 maxDeviationTicks) external view returns (bool withinTolerance, bool stale) {
        (int24 twapTick, bool isStale) = this.getTwapTick();
        if (isStale) {
            return (false, true);
        }
        (, int24 spotTick,,,,,) = pool.slot0();
        int256 diff = int256(spotTick) - int256(twapTick);
        if (diff < 0) diff = -diff;
        withinTolerance = diff <= int256(uint256(maxDeviationTicks));
        stale = false;
    }
}
