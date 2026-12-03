// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {LendingStrategy} from "../../src/strategies/LendingStrategy.sol";
import {LiquidityStrategy} from "../../src/strategies/LiquidityStrategy.sol";
import {MockVault} from "../mocks/Mocks.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract StrategiesTest is GranaryBase {
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
    }

    function test_Lending_DepositWithdrawAll() public {
        vm.prank(executor);
        silo.deploy(address(lending), 200 * ONE_USDG);
        assertEq(lending.balanceOf(address(silo)), 200 * ONE_USDG);
        assertEq(lending.sharesPerSilo(address(silo)), 200 * ONE_USDG);
        vm.prank(alice);
        silo.recall(address(lending), 50 * ONE_USDG);
        assertEq(lending.balanceOf(address(silo)), 150 * ONE_USDG);
        vm.prank(alice);
        silo.recallAll();
        assertEq(lending.balanceOf(address(silo)), 0);
        assertEq(silo.deployed(), 0);
        assertEq(usdg.balanceOf(address(silo)), 1000 * ONE_USDG);
    }

    function test_Lending_YieldAccruesToSilo() public {
        vm.prank(executor);
        silo.deploy(address(lending), 200 * ONE_USDG);
        usdg.mint(address(this), 20 * ONE_USDG);
        usdg.approve(address(mockVault), 20 * ONE_USDG);
        mockVault.donate(20 * ONE_USDG);
        assertApproxEqAbs(lending.balanceOf(address(silo)), 220 * ONE_USDG, 1);
        vm.prank(alice);
        silo.recallAll();
        assertApproxEqAbs(silo.principal(), 1020 * ONE_USDG, 1);
    }

    function test_Lending_NonSiloCallerReverts() public {
        vm.prank(attacker);
        vm.expectRevert(LendingStrategy.NotSiloCaller.selector);
        lending.deposit(address(silo), 1);
    }

    function test_Lending_UnregisteredSiloReverts() public {
        Silo fake = Silo(payable(address(0xBEEF)));
        vm.prank(address(fake));
        vm.expectRevert();
        lending.deposit(address(fake), 1);
    }

    function test_Lending_ConstructorAssetMismatchReverts() public {
        MockVault wrongVault = new MockVault(IERC20(address(weth)));
        vm.expectRevert(LendingStrategy.VaultAssetMismatch.selector);
        new LendingStrategy(address(usdg), address(wrongVault));
    }

    function test_Liquidity_DepositMintsPositionAndExits() public {
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(liquidity), 200 * ONE_USDG);
        assertTrue(liquidity.tokenIdPerSilo(address(silo)) != 0);
        assertTrue(liquidity.balanceOf(address(silo)) > 0);
        router.setRate(1, 500_000_000);
        uint256 balanceBefore = usdg.balanceOf(address(silo));
        vm.prank(alice);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        assertTrue(usdg.balanceOf(address(silo)) > balanceBefore);
    }

    function test_Liquidity_SecondDepositIncreasesPosition() public {
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(liquidity), 100 * ONE_USDG);
        uint256 tokenId = liquidity.tokenIdPerSilo(address(silo));
        vm.prank(executor);
        silo.deploy(address(liquidity), 100 * ONE_USDG);
        assertEq(liquidity.tokenIdPerSilo(address(silo)), tokenId);
    }

    function test_Liquidity_PartialWithdraw() public {
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(liquidity), 200 * ONE_USDG);
        router.setRate(1, 500_000_000);
        vm.prank(alice);
        silo.recall(address(liquidity), 50 * ONE_USDG);
        assertTrue(silo.deployed() < 200 * ONE_USDG);
        vm.prank(alice);
        silo.recallAll();
        // Proportional exits can leave at most a few wei of accounting dust.
        assertLe(silo.deployed(), 2);
    }

    function test_Liquidity_TwapStaleBlocksDeposit() public {
        pool.setStale(true);
        vm.prank(executor);
        vm.expectRevert(LiquidityStrategy.TwapStale.selector);
        silo.deploy(address(liquidity), 10 * ONE_USDG);
    }

    function test_Liquidity_TwapDeviationBlocksDeposit() public {
        pool.setSpotTick(POOL_TICK + 500);
        vm.prank(executor);
        vm.expectRevert(LiquidityStrategy.TwapDeviation.selector);
        silo.deploy(address(liquidity), 10 * ONE_USDG);
    }

    function test_Liquidity_VolumeCapBlocksDeposit() public {
        LiquidityStrategy capped = new LiquidityStrategy(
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
            10 * ONE_USDG
        );
        factory.setStrategyApproval(2, address(capped), true, 2000);
        vm.prank(executor);
        vm.expectRevert(LiquidityStrategy.VolumeCapExceeded.selector);
        silo.deploy(address(capped), 20 * ONE_USDG);
    }

    function test_Liquidity_ExitWorksWhenTwapStale() public {
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(liquidity), 200 * ONE_USDG);
        pool.setStale(true);
        uint256 balanceBefore = usdg.balanceOf(address(silo));
        vm.prank(alice);
        silo.recallAll();
        // The USDG proceeds return immediately. The WETH proceeds stay as a
        // tracked leftover inside the strategy; the unsettled part is booked
        // as a loss for now and recovered as earnings on the next recall.
        assertTrue(usdg.balanceOf(address(silo)) > balanceBefore);
        assertTrue(liquidity.leftoverWethPerSilo(address(silo)) > 0);
        assertEq(silo.deployed(), 0);
        pool.setStale(false);
        router.setRate(1, 500_000_000);
        vm.prank(alice);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        assertEq(liquidity.leftoverWethPerSilo(address(silo)), 0);
        // The leftover came back through the earnings path: principal is whole again.
        assertApproxEqAbs(silo.principal(), 1000 * ONE_USDG, 2);
        assertApproxEqAbs(usdg.balanceOf(address(silo)), 1000 * ONE_USDG, 2);
    }

    function test_Liquidity_ConstructorPoolMismatchReverts() public {
        vm.expectRevert(LiquidityStrategy.PoolMismatch.selector);
        new LiquidityStrategy(
            address(usdg),
            address(stockA),
            address(pool),
            address(router),
            address(positionManager),
            address(oracle),
            -887272,
            887272,
            100,
            100,
            1e30
        );
    }

    function test_Liquidity_ConstructorInvalidRangeReverts() public {
        vm.expectRevert(LiquidityStrategy.InvalidTickRange.selector);
        new LiquidityStrategy(
            address(usdg),
            address(weth),
            address(pool),
            address(router),
            address(positionManager),
            address(oracle),
            100,
            -100,
            100,
            100,
            1e30
        );
    }

    function test_Liquidity_NonSiloCallerReverts() public {
        vm.prank(attacker);
        vm.expectRevert(LiquidityStrategy.NotSiloCaller.selector);
        liquidity.deposit(address(silo), 1);
    }

    function test_Strategies_Versions() public view {
        assertEq(lending.VERSION(), 1);
        assertEq(liquidity.VERSION(), 1);
    }
}
