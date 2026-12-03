// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {GranaryFactory} from "../../src/GranaryFactory.sol";
import {Silo} from "../../src/Silo.sol";

contract GranaryFactoryTest is GranaryBase {
    function test_CreateSilo_RegistersAndInitializes() public {
        Silo silo = _createUsdgSilo(alice, 2);
        assertTrue(factory.isSilo(address(silo)));
        assertEq(factory.totalSilos(), 1);
        assertEq(silo.owner(), alice);
        assertEq(silo.asset(), address(usdg));
        assertEq(silo.profileId(), 2);
        assertEq(silo.deployCapBps(), 2000);
        assertEq(silo.minDeposit(), TEN_USDG);
        address[] memory silos = factory.silosOf(alice);
        assertEq(silos.length, 1);
        assertEq(silos[0], address(silo));
    }

    function test_CreateSilo_UniqueAddressesPerNonce() public {
        Silo first = _createUsdgSilo(alice, 2);
        Silo second = _createUsdgSilo(alice, 2);
        assertTrue(address(first) != address(second));
        assertEq(factory.silosOf(alice).length, 2);
    }

    function test_CreateSilo_RevertsOnInvalidProfile() public {
        vm.prank(alice);
        vm.expectRevert(GranaryFactory.InvalidProfile.selector);
        factory.createSilo(address(usdg), 6);
    }

    function test_CreateSilo_RevertsOnUnsupportedAsset() public {
        vm.prank(alice);
        vm.expectRevert(GranaryFactory.AssetNotSupported.selector);
        factory.createSilo(address(stockA), 0);
    }

    function test_CreateSilo_RevertsOnZeroAsset() public {
        vm.prank(alice);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.createSilo(address(0), 0);
    }

    function test_AdminSetters_OnlyOwner() public {
        vm.startPrank(attacker);
        vm.expectRevert();
        factory.setExecutor(attacker);
        vm.expectRevert();
        factory.setGuardian(attacker);
        vm.expectRevert();
        factory.setYieldReserve(attacker);
        vm.expectRevert();
        factory.setAssetSupported(address(stockA), true);
        vm.expectRevert();
        factory.setMinDeposit(address(usdg), 1);
        vm.expectRevert();
        factory.setCaps(address(usdg), 1, 1);
        vm.expectRevert();
        factory.setStrategyApproval(0, address(lending), false, 0);
        vm.stopPrank();
    }

    function test_AdminSetters_UpdateState() public {
        factory.setExecutor(bob);
        assertEq(factory.executor(), bob);
        factory.setGuardian(bob);
        assertEq(factory.guardian(), bob);
        factory.setAssetSupported(address(stockA), true);
        assertTrue(factory.isAssetSupported(address(stockA)));
        factory.setMinDeposit(address(usdg), 5_000_000);
        assertEq(factory.minDeposit(address(usdg)), 5_000_000);
        factory.setCaps(address(usdg), 100 * ONE_USDG, 1000 * ONE_USDG);
        assertEq(factory.siloCap(address(usdg)), 100 * ONE_USDG);
        assertEq(factory.globalCap(address(usdg)), 1000 * ONE_USDG);
        factory.setStrategyApproval(1, address(lending), false, 500);
        assertFalse(factory.isStrategyApprovedForProfile(1, address(lending)));
        assertEq(factory.strategyMaxWeightBps(1, address(lending)), 500);
    }

    function test_AdminSetters_RevertOnZeroAddress() public {
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setExecutor(address(0));
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setGuardian(address(0));
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setYieldReserve(address(0));
    }

    function test_SetStrategyApproval_RevertsOnInvalidProfile() public {
        vm.expectRevert(GranaryFactory.InvalidProfile.selector);
        factory.setStrategyApproval(6, address(lending), true, 2000);
    }

    function test_SetDepositsPaused_GuardianAndOwnerOnly() public {
        vm.prank(attacker);
        vm.expectRevert(GranaryFactory.NotGuardian.selector);
        factory.setDepositsPaused(true);
        vm.prank(guardian);
        factory.setDepositsPaused(true);
        assertTrue(factory.depositsPaused());
        factory.setDepositsPaused(false);
        assertFalse(factory.depositsPaused());
    }

    function test_RecordDeposit_OnlySiloAndGlobalCap() public {
        vm.expectRevert(GranaryFactory.NotSilo.selector);
        factory.recordDeposit(address(usdg), 100);
        factory.setCaps(address(usdg), 0, 150 * ONE_USDG);
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        assertEq(factory.totalPrincipal(address(usdg)), 100 * ONE_USDG);
        vm.startPrank(alice);
        usdg.approve(address(silo), 100 * ONE_USDG);
        vm.expectRevert(GranaryFactory.AboveGlobalCap.selector);
        silo.deposit(100 * ONE_USDG);
        vm.stopPrank();
    }

    function test_RecordWithdraw_ExceedsTrackedReverts() public {
        Silo silo = _createUsdgSilo(alice, 2);
        vm.prank(address(silo));
        vm.expectRevert(GranaryFactory.WithdrawExceedsTracked.selector);
        factory.recordWithdraw(address(usdg), 1);
    }

    function test_FactoryBalance_StaysZeroAcrossFlows() public {
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        vm.prank(alice);
        silo.recallAll();
        vm.prank(alice);
        silo.withdraw(100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(factory)), 0);
        assertEq(address(factory).balance, 0);
    }

    function test_Version() public view {
        assertEq(factory.VERSION(), 1);
    }
}
