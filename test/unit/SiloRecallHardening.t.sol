// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {ReentrantStrategy, LyingStrategy, RevertingStrategy} from "../mocks/Mocks.sol";

/// @notice Covers the recall hardening: CEI ordering in _recall, the strategy
///         return-value check, recallAllFrom, and skip-on-fail in recallAll.
contract SiloRecallHardeningTest is GranaryBase {
    ReentrantStrategy internal reentrant;
    LyingStrategy internal lying;
    RevertingStrategy internal broken;
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        reentrant = new ReentrantStrategy(address(usdg));
        lying = new LyingStrategy(address(usdg));
        broken = new RevertingStrategy(address(usdg));
        factory.setStrategyApproval(2, address(reentrant), true, 2000);
        factory.setStrategyApproval(2, address(lying), true, 2000);
        factory.setStrategyApproval(2, address(broken), true, 2000);
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
    }

    function _deploy(address strategy, uint256 amount) internal {
        vm.prank(executor);
        silo.deploy(strategy, amount);
    }

    function _assertRecallSkippedLogged(Vm.Log[] memory logs, address strategy) internal pure {
        bytes32 topic = keccak256("RecallSkipped(address)");
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics.length > 1 && logs[i].topics[0] == topic) {
                assertEq(address(uint160(uint256(logs[i].topics[1]))), strategy);
                return;
            }
        }
        assertTrue(false, "RecallSkipped not emitted");
    }

    // ------------------------------------------------------------ reentrancy

    function test_ReentrantStrategy_CannotReenterDuringRecall() public {
        _deploy(address(reentrant), 20 * ONE_USDG);
        reentrant.arm(abi.encodeWithSignature("recall(address,uint256)", address(reentrant), 20 * ONE_USDG));
        vm.prank(alice);
        silo.recall(address(reentrant), 20 * ONE_USDG);
        assertFalse(reentrant.reentrySucceeded());
        assertEq(silo.deployed(), 0);
        assertEq(silo.deployedPerStrategy(address(reentrant)), 0);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
        assertEq(reentrant.balances(address(silo)), 0);
    }

    function test_ReentrantStrategy_CannotReenterDuringRecallAll() public {
        _deploy(address(reentrant), 20 * ONE_USDG);
        reentrant.arm(abi.encodeWithSignature("withdraw(uint256)", 10 * ONE_USDG));
        vm.prank(alice);
        silo.recallAll();
        assertFalse(reentrant.reentrySucceeded());
        assertEq(silo.deployed(), 0);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
    }

    function test_ReentrantStrategy_CannotCallRecallOneExternal() public {
        _deploy(address(reentrant), 20 * ONE_USDG);
        reentrant.arm(abi.encodeWithSignature("recallOneExternal(address)", address(reentrant)));
        vm.prank(alice);
        silo.recallAll();
        assertFalse(reentrant.reentrySucceeded());
        assertEq(silo.deployed(), 0);
        assertEq(silo.principal(), 100 * ONE_USDG);
    }

    function test_RecallOneExternal_OnlySelf() public {
        vm.prank(attacker);
        vm.expectRevert(Silo.NotSelf.selector);
        silo.recallOneExternal(address(mockStrategyUsdg));
        vm.prank(alice);
        vm.expectRevert(Silo.NotSelf.selector);
        silo.recallOneExternal(address(mockStrategyUsdg));
    }

    // --------------------------------------------------------- return values

    function test_LyingStrategy_RecallRevertsWhenReportExceedsSent() public {
        _deploy(address(lying), 20 * ONE_USDG);
        lying.setBehavior(10_000, 10_001); // sends 100%, reports 100.01%
        vm.prank(alice);
        vm.expectRevert(Silo.StrategyReturnMismatch.selector);
        silo.recall(address(lying), 20 * ONE_USDG);
        // The whole recall rolled back: position and principal untouched.
        assertEq(silo.deployed(), 20 * ONE_USDG);
        assertEq(silo.deployedPerStrategy(address(lying)), 20 * ONE_USDG);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 80 * ONE_USDG);
    }

    function test_LyingStrategy_RecallAllFromRevertsWhenSentBelowReport() public {
        _deploy(address(lying), 20 * ONE_USDG);
        lying.setBehavior(9_000, 10_000); // sends 90%, reports 100%: silent-loss lie
        vm.prank(alice);
        vm.expectRevert(Silo.StrategyReturnMismatch.selector);
        silo.recallAllFrom(address(lying));
        assertEq(silo.deployed(), 20 * ONE_USDG);
        assertEq(silo.principal(), 100 * ONE_USDG);
    }

    function test_LyingStrategy_HonestLossStillBooksLoss() public {
        _deploy(address(lying), 20 * ONE_USDG);
        lying.setBehavior(9_000, 9_000); // sends and honestly reports 90%
        vm.expectEmit(true, false, false, true, address(silo));
        emit Silo.LossRealized(address(lying), 2 * ONE_USDG);
        vm.prank(alice);
        silo.recallAllFrom(address(lying));
        assertEq(silo.deployed(), 0);
        assertEq(silo.principal(), 98 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 98 * ONE_USDG);
    }

    function test_RecallAllFrom_LossEventWithMockStrategy() public {
        _deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        mockStrategyUsdg.setReturnBps(5_000); // returns half, reports honestly
        vm.expectEmit(true, false, false, true, address(silo));
        emit Silo.LossRealized(address(mockStrategyUsdg), 10 * ONE_USDG);
        vm.prank(alice);
        silo.recallAllFrom(address(mockStrategyUsdg));
        assertEq(silo.deployed(), 0);
        assertEq(silo.principal(), 90 * ONE_USDG);
    }

    // ------------------------------------------------------------ recallAll

    function test_RecallAll_SkipsRevertingStrategy() public {
        _deploy(address(mockStrategyUsdg), 10 * ONE_USDG);
        _deploy(address(broken), 10 * ONE_USDG);
        broken.setRevertOnExit(true);

        vm.recordLogs();
        vm.prank(alice);
        silo.recallAll();
        _assertRecallSkippedLogged(vm.getRecordedLogs(), address(broken));

        assertEq(silo.deployedPerStrategy(address(mockStrategyUsdg)), 0);
        assertEq(silo.deployedPerStrategy(address(broken)), 10 * ONE_USDG);
        assertEq(silo.deployed(), 10 * ONE_USDG);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 90 * ONE_USDG);

        // Once the strategy recovers, a later recallAll exits it normally.
        broken.setRevertOnExit(false);
        vm.prank(alice);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
    }

    function test_RecallAll_SkipsStrategyWithRevertingBalanceOf() public {
        _deploy(address(broken), 10 * ONE_USDG);
        vm.prank(alice);
        silo.recallAllFrom(address(broken));
        assertEq(silo.deployed(), 0);

        // Recorded position is settled, so recallAll consults balanceOf for
        // residual value; a reverting balanceOf must be skipped, not fatal.
        broken.setRevertOnBalanceOf(true);
        vm.recordLogs();
        vm.prank(alice);
        silo.recallAll();
        _assertRecallSkippedLogged(vm.getRecordedLogs(), address(broken));
        assertEq(silo.principal(), 100 * ONE_USDG);
    }

    function test_RecallAll_LyingStrategyIsSkippedNotFatal() public {
        _deploy(address(mockStrategyUsdg), 10 * ONE_USDG);
        _deploy(address(lying), 10 * ONE_USDG);
        lying.setBehavior(10_000, 10_001);

        vm.recordLogs();
        vm.prank(alice);
        silo.recallAll();
        _assertRecallSkippedLogged(vm.getRecordedLogs(), address(lying));

        assertEq(silo.deployedPerStrategy(address(mockStrategyUsdg)), 0);
        assertEq(silo.deployedPerStrategy(address(lying)), 10 * ONE_USDG);
        assertEq(silo.principal(), 100 * ONE_USDG);
    }

    // ---------------------------------------------------------- recallAllFrom

    function test_RecallAllFrom_FullExitOneStrategy() public {
        _deploy(address(mockStrategyUsdg), 10 * ONE_USDG);
        _deploy(address(broken), 10 * ONE_USDG);

        vm.prank(alice);
        silo.recallAllFrom(address(mockStrategyUsdg));
        assertEq(silo.deployedPerStrategy(address(mockStrategyUsdg)), 0);
        assertEq(silo.deployedPerStrategy(address(broken)), 10 * ONE_USDG);
        assertEq(silo.deployed(), 10 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 90 * ONE_USDG);

        // The executor may also run a per-strategy full exit.
        vm.prank(executor);
        silo.recallAllFrom(address(broken));
        assertEq(silo.deployed(), 0);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
    }

    function test_RecallAllFrom_AuthEnforced() public {
        _deploy(address(mockStrategyUsdg), 10 * ONE_USDG);
        vm.prank(attacker);
        vm.expectRevert(Silo.NotOwnerOrExecutor.selector);
        silo.recallAllFrom(address(mockStrategyUsdg));
        vm.prank(bob);
        vm.expectRevert(Silo.NotOwnerOrExecutor.selector);
        silo.recallAllFrom(address(mockStrategyUsdg));
        vm.prank(alice);
        vm.expectRevert(Silo.ZeroAddress.selector);
        silo.recallAllFrom(address(0));
        assertEq(silo.deployed(), 10 * ONE_USDG);
    }

    function test_RecallAllFrom_UntrackedStrategyIsNoOp() public {
        // A strategy this Silo never used: nothing settled, nothing returned.
        vm.prank(alice);
        silo.recallAllFrom(address(mockStrategyUsdg));
        assertEq(silo.deployed(), 0);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
    }
}
