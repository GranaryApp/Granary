// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {SheafBasket} from "../../src/sheaf/SheafBasket.sol";
import {LendingStrategy} from "../../src/strategies/LendingStrategy.sol";
import {GranaryFactory} from "../../src/GranaryFactory.sol";
import {ReentrantToken} from "../mocks/Mocks.sol";

/// @notice Owner contract that tries to reenter during an ETH withdrawal.
contract MaliciousOwner {
    Silo public silo;
    bool public armed;
    bool public reentrySucceeded;

    function createSilo(GranaryFactory factory, address weth) external {
        silo = Silo(payable(factory.createSilo(weth, 2)));
    }

    function depositETH() external {
        silo.depositETH{value: 1 ether}();
    }

    function attackWithdraw(uint256 amount) external {
        armed = true;
        reentrySucceeded = false;
        silo.withdrawETH(amount);
    }

    receive() external payable {
        if (armed) {
            armed = false;
            (bool success,) = address(silo).call(abi.encodeWithSignature("withdrawETH(uint256)", 0.1 ether));
            reentrySucceeded = success;
        }
    }
}

contract AttackTest is GranaryBase {
    function test_Attack_ReentrantOwnerCannotDoubleWithdraw() public {
        MaliciousOwner malicious = new MaliciousOwner();
        malicious.createSilo(factory, address(weth));
        vm.deal(address(malicious), 1 ether);
        malicious.depositETH();
        Silo silo = malicious.silo();
        assertEq(silo.principal(), 1 ether);
        assertEq(address(malicious).balance, 0);
        malicious.attackWithdraw(0.5 ether);
        assertFalse(malicious.reentrySucceeded());
        assertEq(silo.principal(), 0.5 ether);
        assertEq(address(malicious).balance, 0.5 ether);
    }

    function test_Attack_ReentrantTokenCannotReenterDeposit() public {
        ReentrantToken token = new ReentrantToken();
        factory.setAssetSupported(address(token), true);
        factory.setMinDeposit(address(token), 1);
        vm.prank(alice);
        address siloAddress = factory.createSilo(address(token), 2);
        Silo silo = Silo(payable(siloAddress));
        token.mint(alice, 1000 ether);
        token.arm(address(silo), abi.encodeWithSignature("deposit(uint256)", 1));
        vm.startPrank(alice);
        token.approve(address(silo), 100 ether);
        silo.deposit(100 ether);
        vm.stopPrank();
        assertFalse(token.reentrySucceeded());
        assertEq(silo.principal(), 100 ether);
    }

    function test_Attack_ExecutorCannotWithdrawToItself() public {
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.NotOwner.selector);
        silo.withdraw(100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(LendingStrategy.NotSiloCaller.selector);
        lending.deposit(address(silo), 1);
        assertEq(usdg.balanceOf(executor), 0);
    }

    function test_Attack_ExecutorCannotExceedCap() public {
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.ExceedsCap.selector);
        silo.deploy(address(lending), 100 * ONE_USDG);
    }

    function test_Attack_TwapManipulationBlocksLiquidityDeploy() public {
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
        pool.setSpotTick(POOL_TICK + 10_000);
        vm.prank(executor);
        vm.expectRevert();
        silo.deploy(address(liquidity), 10 * ONE_USDG);
        pool.setSpotTick(POOL_TICK);
        pool.setTwapTick(POOL_TICK + 10_000);
        vm.prank(executor);
        vm.expectRevert();
        silo.deploy(address(liquidity), 10 * ONE_USDG);
    }

    function test_Attack_PausedStockTokenUnbundleStillPaysOthers() public {
        SheafBasket basket = _createBasket(alice);
        uint256[] memory required = basket.previewBundle(10 ether);
        vm.startPrank(alice);
        stockA.approve(address(basket), required[0]);
        stockB.approve(address(basket), required[1]);
        basket.bundle(10 ether);
        vm.stopPrank();
        stockA.setPaused(true);
        stockB.setBlocked(alice, true);
        uint256 units = basket.balanceOf(alice);
        vm.prank(alice);
        basket.unbundle(units);
        assertTrue(basket.owed(alice, address(stockA)) > 0);
        assertTrue(basket.owed(alice, address(stockB)) > 0);
        stockA.setPaused(false);
        stockB.setBlocked(alice, false);
        vm.startPrank(alice);
        basket.claimOwed(address(stockA));
        basket.claimOwed(address(stockB));
        vm.stopPrank();
        assertEq(basket.owed(alice, address(stockA)), 0);
        assertEq(basket.owed(alice, address(stockB)), 0);
    }

    function test_Attack_DoubleCreditAndDoubleClaimFail() public {
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        usdg.mint(address(this), 10 * ONE_USDG);
        usdg.approve(address(reserve), 10 * ONE_USDG);
        reserve.fund(address(usdg), 10 * ONE_USDG);
        vm.prank(executor);
        silo.creditYield(10 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert();
        silo.creditYield(1);
        vm.prank(alice);
        silo.claimYield();
        vm.prank(alice);
        vm.expectRevert(Silo.NoYield.selector);
        silo.claimYield();
    }

    function test_Attack_DustDepositsRevert() public {
        Silo silo = _createUsdgSilo(alice, 2);
        vm.startPrank(alice);
        usdg.approve(address(silo), 1);
        vm.expectRevert(Silo.BelowMinimum.selector);
        silo.deposit(1);
        vm.stopPrank();
        SheafBasket basket = _createBasket(alice);
        vm.prank(alice);
        vm.expectRevert(SheafBasket.ZeroAmount.selector);
        basket.bundle(0);
    }
}
