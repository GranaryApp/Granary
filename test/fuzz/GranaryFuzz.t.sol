// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {SheafBasket} from "../../src/sheaf/SheafBasket.sol";

contract GranaryFuzzTest is GranaryBase {
    function testFuzz_DepositWithdraw(uint256 depositAmount, uint256 withdrawAmount) public {
        depositAmount = bound(depositAmount, TEN_USDG, 500_000 * ONE_USDG);
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, depositAmount);
        withdrawAmount = bound(withdrawAmount, 0, depositAmount);
        if (withdrawAmount == 0) {
            vm.prank(alice);
            vm.expectRevert(Silo.ZeroAmount.selector);
            silo.withdraw(0);
            return;
        }
        uint256 balanceBefore = usdg.balanceOf(alice);
        vm.prank(alice);
        silo.withdraw(withdrawAmount);
        assertEq(silo.principal(), depositAmount - withdrawAmount);
        assertEq(usdg.balanceOf(alice), balanceBefore + withdrawAmount);
        assertEq(usdg.balanceOf(address(silo)), depositAmount - withdrawAmount);
    }

    function testFuzz_DeployNeverExceedsCap(uint256 depositAmount, uint256 deployAmount) public {
        depositAmount = bound(depositAmount, TEN_USDG, 500_000 * ONE_USDG);
        deployAmount = bound(deployAmount, 1, 500_000 * ONE_USDG);
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, depositAmount);
        uint256 cap = (depositAmount * 2000) / 10_000;
        vm.prank(executor);
        if (deployAmount > cap) {
            vm.expectRevert(Silo.ExceedsCap.selector);
            silo.deploy(address(mockStrategyUsdg), deployAmount);
        } else {
            silo.deploy(address(mockStrategyUsdg), deployAmount);
            assertEq(silo.deployed(), deployAmount);
        }
        assertLe(silo.deployed(), (silo.principal() * silo.deployCapBps()) / 10_000);
    }

    function testFuzz_RecallAccounting(uint256 depositAmount, uint256 deployAmount, uint256 recallAmount) public {
        depositAmount = bound(depositAmount, 100 * ONE_USDG, 500_000 * ONE_USDG);
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, depositAmount);
        uint256 cap = (depositAmount * 2000) / 10_000;
        deployAmount = bound(deployAmount, 1, cap);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), deployAmount);
        recallAmount = bound(recallAmount, 1, deployAmount);
        vm.prank(alice);
        silo.recall(address(mockStrategyUsdg), recallAmount);
        assertEq(silo.deployed(), deployAmount - recallAmount);
        assertEq(silo.principal(), depositAmount);
        assertEq(usdg.balanceOf(address(silo)), depositAmount - (deployAmount - recallAmount));
    }

    function testFuzz_BundleUnbundleBacking(uint256 units) public {
        units = bound(units, 1, 1000 ether);
        SheafBasket basket = _createBasket(alice);
        uint256[] memory required = basket.previewBundle(units);
        vm.startPrank(alice);
        stockA.approve(address(basket), required[0]);
        stockB.approve(address(basket), required[1]);
        basket.bundle(units);
        vm.stopPrank();
        assertEq(basket.totalSupply(), units);
        assertTrue(stockA.balanceOf(address(basket)) >= (units * 3 ether) / 1e18);
        assertTrue(stockB.balanceOf(address(basket)) >= (units * 2 ether) / 1e18);
        uint256 userUnits = basket.balanceOf(alice);
        uint256[] memory payouts = basket.previewUnbundle(userUnits);
        uint256 stockABefore = stockA.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        vm.prank(alice);
        basket.unbundle(userUnits);
        assertEq(stockA.balanceOf(alice), stockABefore + payouts[0]);
        assertEq(stockB.balanceOf(alice), stockBBefore + payouts[1]);
        uint256 supply = basket.totalSupply();
        assertTrue(stockA.balanceOf(address(basket)) >= (supply * 3 ether) / 1e18);
        assertTrue(stockB.balanceOf(address(basket)) >= (supply * 2 ether) / 1e18);
    }

    function testFuzz_CreditClaim(uint256 fundAmount, uint256 creditAmount) public {
        fundAmount = bound(fundAmount, 1, 100_000 * ONE_USDG);
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        usdg.mint(address(this), fundAmount);
        usdg.approve(address(reserve), fundAmount);
        reserve.fund(address(usdg), fundAmount);
        creditAmount = bound(creditAmount, 1, fundAmount);
        vm.prank(executor);
        silo.creditYield(creditAmount);
        assertEq(reserve.reserved(address(silo)), creditAmount);
        assertLe(silo.creditedYield(), usdg.balanceOf(address(reserve)));
        uint256 balanceBefore = usdg.balanceOf(alice);
        vm.prank(alice);
        silo.claimYield();
        assertEq(usdg.balanceOf(alice), balanceBefore + creditAmount);
        assertEq(silo.creditedYield(), 0);
    }
}
