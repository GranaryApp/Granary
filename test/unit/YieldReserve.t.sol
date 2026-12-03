// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {YieldReserve} from "../../src/YieldReserve.sol";
import {Silo} from "../../src/Silo.sol";

contract YieldReserveTest is GranaryBase {
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
    }

    function _fund(uint256 amount) internal {
        usdg.mint(address(this), amount);
        usdg.approve(address(reserve), amount);
        reserve.fund(address(usdg), amount);
    }

    function test_FundAndAvailable() public {
        _fund(50 * ONE_USDG);
        assertEq(reserve.available(address(usdg)), 50 * ONE_USDG);
    }

    function test_Fund_RevertsOnZero() public {
        vm.expectRevert(YieldReserve.ZeroAmount.selector);
        reserve.fund(address(usdg), 0);
        vm.expectRevert(YieldReserve.ZeroAddress.selector);
        reserve.fund(address(0), 1);
    }

    function test_Credit_OnlySilo() public {
        _fund(50 * ONE_USDG);
        vm.prank(attacker);
        vm.expectRevert(YieldReserve.NotSilo.selector);
        reserve.credit(1);
    }

    function test_Credit_ExceedsAvailableReverts() public {
        _fund(10 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(YieldReserve.InsufficientAvailable.selector);
        silo.creditYield(11 * ONE_USDG);
    }

    function test_CreditAndPayout_FullFlow() public {
        _fund(50 * ONE_USDG);
        vm.prank(executor);
        silo.creditYield(30 * ONE_USDG);
        assertEq(reserve.reserved(address(silo)), 30 * ONE_USDG);
        assertEq(reserve.available(address(usdg)), 20 * ONE_USDG);
        uint256 balanceBefore = usdg.balanceOf(alice);
        vm.prank(alice);
        silo.claimYield();
        assertEq(usdg.balanceOf(alice), balanceBefore + 30 * ONE_USDG);
        assertEq(reserve.reserved(address(silo)), 0);
        assertEq(reserve.totalReserved(address(usdg)), 0);
    }

    function test_Payout_RequiresFullAmountAndOwner() public {
        _fund(50 * ONE_USDG);
        vm.prank(executor);
        silo.creditYield(30 * ONE_USDG);
        vm.prank(address(silo));
        vm.expectRevert(YieldReserve.PayoutNotFullAmount.selector);
        reserve.payout(alice, 10 * ONE_USDG);
        vm.prank(address(silo));
        vm.expectRevert(YieldReserve.PayoutNotFullAmount.selector);
        reserve.payout(bob, 30 * ONE_USDG);
    }

    function test_DoubleCredit_CannotExceedFunded() public {
        _fund(50 * ONE_USDG);
        vm.prank(executor);
        silo.creditYield(50 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(YieldReserve.InsufficientAvailable.selector);
        silo.creditYield(1);
    }

    function test_SetFactory_OnlyOnce() public {
        YieldReserve fresh = new YieldReserve(address(this));
        fresh.setFactory(address(factory));
        vm.expectRevert(YieldReserve.FactoryAlreadySet.selector);
        fresh.setFactory(address(factory));
    }

    function test_Credit_BeforeFactorySetReverts() public {
        YieldReserve fresh = new YieldReserve(address(this));
        vm.prank(address(silo));
        vm.expectRevert(YieldReserve.FactoryNotSet.selector);
        fresh.credit(1);
    }

    function test_Version() public view {
        assertEq(reserve.VERSION(), 1);
    }
}
