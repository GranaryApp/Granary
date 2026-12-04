// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {LiquidityStrategy} from "../../src/strategies/LiquidityStrategy.sol";

/// @notice Covers L-1: the LiquidityStrategy volume cap is denominated in
///         USDG value in both directions. Deposits consume USDG directly;
///         exit swaps convert WETH wei to USDG value at the spot estimate
///         before consuming, so the cap cannot be bypassed by mixing
///         6-decimal USDG with 18-decimal wei, and shifting the WETH price
///         shifts consumption proportionally.
contract LiquidityVolumeCapTest is GranaryBase {
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
    }

    function _deployCapped(uint256 cap, uint256 amount) internal returns (LiquidityStrategy capped) {
        capped = new LiquidityStrategy(
            address(usdg),
            address(weth),
            address(pool),
            address(router),
            address(positionManager),
            address(oracle),
            -887272,
            887272,
            100,
            100,
            cap
        );
        factory.setStrategyApproval(2, address(capped), true, 2000);
        vm.prank(executor);
        silo.deploy(address(capped), amount);
    }

    /// @notice Doubles the pool price (sqrt price times sqrt(2)).
    function _doublePrice() internal {
        uint160 doubled = uint160((uint256(SQRT_PRICE_X96) * 14_142_135_623_730_951) / 1e16);
        pool.setSqrtPriceX96(doubled);
    }

    function test_VolumeCap_ExitConsumesUsdgValueNotWei() public {
        router.setRate(500_000_000, 1);
        LiquidityStrategy capped = _deployCapped(1000 * ONE_USDG, 100 * ONE_USDG);
        // Deposit consumed the cap in USDG units.
        assertEq(capped.windowVolume(), 100 * ONE_USDG);

        vm.warp(block.timestamp + 3601);
        router.setRate(1, 500_000_000);
        vm.prank(alice);
        silo.recallAllFrom(address(capped));

        // The exit swapped 0.025 WETH (2.5e16 wei). At 2,000 USDG/WETH that
        // is 50 USDG of cap, not 2.5e16 units of cap.
        assertApproxEqAbs(capped.windowVolume(), 50 * ONE_USDG, ONE_USDG / 10);
        assertLt(capped.windowVolume(), 1e12);
        assertEq(capped.leftoverWethPerSilo(address(silo)), 0);
        assertApproxEqAbs(usdg.balanceOf(address(silo)), 1000 * ONE_USDG, 2);
    }

    function test_VolumeCap_DoubledPriceDoublesConsumption() public {
        router.setRate(500_000_000, 1);
        LiquidityStrategy capped = _deployCapped(1000 * ONE_USDG, 100 * ONE_USDG);
        assertEq(capped.windowVolume(), 100 * ONE_USDG);

        vm.warp(block.timestamp + 3601);
        _doublePrice();
        // Router now pays the doubled price: 0.025 WETH -> 100 USDG.
        router.setRate(2, 500_000_000);
        vm.prank(alice);
        silo.recallAllFrom(address(capped));

        // Same 2.5e16 wei, twice the USDG value, twice the cap consumed.
        assertApproxEqAbs(capped.windowVolume(), 100 * ONE_USDG, ONE_USDG / 10);
        assertGt(capped.windowVolume(), 90 * ONE_USDG);
        assertEq(capped.leftoverWethPerSilo(address(silo)), 0);
    }

    function test_VolumeCap_DepositAndExitShareOneBudget() public {
        router.setRate(500_000_000, 1);
        LiquidityStrategy capped = _deployCapped(120 * ONE_USDG, 100 * ONE_USDG);
        assertEq(capped.windowVolume(), 100 * ONE_USDG);

        // Same window: the exit swap is worth 50 USDG, and 100 + 50 > 120,
        // so the soft check fails and the WETH stays as leftover. The USDG
        // proceeds still return; the exit is never blocked outright.
        router.setRate(1, 500_000_000);
        vm.prank(alice);
        silo.recallAllFrom(address(capped));
        assertEq(capped.windowVolume(), 100 * ONE_USDG);
        assertEq(capped.leftoverWethPerSilo(address(silo)), 0.025 ether);
        assertEq(silo.deployed(), 0);
        assertEq(usdg.balanceOf(address(silo)), 950 * ONE_USDG);

        // Next window the leftover swaps under a fresh budget.
        vm.warp(block.timestamp + 3601);
        vm.prank(alice);
        silo.recallAll();
        assertApproxEqAbs(capped.windowVolume(), 50 * ONE_USDG, ONE_USDG / 10);
        assertEq(capped.leftoverWethPerSilo(address(silo)), 0);
        assertApproxEqAbs(usdg.balanceOf(address(silo)), 1000 * ONE_USDG, 2);
    }

    function test_VolumeCap_PriceShiftBindsCapOnValue() public {
        // Base price: deposit 60 consumes 60; exit WETH is worth 30; the
        // combined 90 fits under the 100 cap and the swap proceeds.
        router.setRate(500_000_000, 1);
        LiquidityStrategy base = _deployCapped(100 * ONE_USDG, 60 * ONE_USDG);
        router.setRate(1, 500_000_000);
        vm.prank(alice);
        silo.recallAllFrom(address(base));
        assertEq(base.leftoverWethPerSilo(address(silo)), 0);
        assertApproxEqAbs(base.windowVolume(), 90 * ONE_USDG, ONE_USDG / 10);

        // Identical wei amounts, price doubled before the exit: the same
        // 0.015 WETH is now worth 60 USDG, 60 + 60 > 100, so the cap binds
        // on value and the WETH stays as leftover.
        router.setRate(500_000_000, 1);
        LiquidityStrategy shifted = _deployCapped(100 * ONE_USDG, 60 * ONE_USDG);
        _doublePrice();
        router.setRate(2, 500_000_000);
        vm.prank(alice);
        silo.recallAllFrom(address(shifted));
        assertEq(shifted.windowVolume(), 60 * ONE_USDG);
        assertEq(shifted.leftoverWethPerSilo(address(silo)), 0.015 ether);
    }
}
