// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {GranaryTimelock} from "../../src/governance/GranaryTimelock.sol";

contract OracleAndTimelockTest is GranaryBase {
    function test_TwapTick_ReturnsAverage() public view {
        (int24 tick, bool stale) = oracle.getTwapTick();
        assertEq(tick, POOL_TICK);
        assertFalse(stale);
    }

    function test_TwapTick_StaleWhenObserveReverts() public {
        pool.setStale(true);
        (, bool stale) = oracle.getTwapTick();
        assertTrue(stale);
        (bool withinTolerance, bool staleFlag) = oracle.isSpotWithinTwap(100);
        assertFalse(withinTolerance);
        assertTrue(staleFlag);
    }

    function test_SpotWithinTwap() public {
        (bool withinTolerance,) = oracle.isSpotWithinTwap(100);
        assertTrue(withinTolerance);
        pool.setSpotTick(POOL_TICK + 101);
        (bool outside,) = oracle.isSpotWithinTwap(100);
        assertFalse(outside);
        assertEq(oracle.getSpotTick(), POOL_TICK + 101);
    }

    function test_Oracle_Version() public view {
        assertEq(oracle.VERSION(), 1);
        assertEq(oracle.WINDOW(), 1800);
    }

    function test_Timelock_MinDelayIs48Hours() public {
        address[] memory proposers = new address[](1);
        proposers[0] = safe;
        address[] memory executors = new address[](1);
        executors[0] = safe;
        GranaryTimelock timelock = new GranaryTimelock(proposers, executors, address(this));
        assertEq(timelock.getMinDelay(), 48 hours);
        assertEq(timelock.VERSION(), 1);
    }

    function test_Timelock_ExecuteOnlyAfterDelay() public {
        address[] memory proposers = new address[](1);
        proposers[0] = safe;
        address[] memory executors = new address[](1);
        executors[0] = safe;
        GranaryTimelock timelock = new GranaryTimelock(proposers, executors, address(this));
        bytes memory data = abi.encodeWithSignature("setExecutor(address)", bob);
        vm.prank(safe);
        timelock.schedule(address(factory), 0, data, bytes32(0), bytes32(0), 48 hours);
        vm.prank(safe);
        vm.expectRevert();
        timelock.execute(address(factory), 0, data, bytes32(0), bytes32(0));
        vm.warp(block.timestamp + 48 hours);
        vm.prank(safe);
        vm.expectRevert();
        timelock.execute(address(factory), 0, data, bytes32(0), bytes32(0));
    }

    function test_Timelock_OwnedFactoryAdminFlow() public {
        address[] memory proposers = new address[](1);
        proposers[0] = safe;
        address[] memory executors = new address[](1);
        executors[0] = safe;
        GranaryTimelock timelock = new GranaryTimelock(proposers, executors, address(this));
        factory.transferOwnership(address(timelock));
        vm.prank(address(timelock));
        factory.acceptOwnership();
        bytes memory data = abi.encodeWithSignature("setExecutor(address)", bob);
        vm.prank(safe);
        timelock.schedule(address(factory), 0, data, bytes32(0), bytes32(0), 48 hours);
        vm.warp(block.timestamp + 48 hours);
        vm.prank(safe);
        timelock.execute(address(factory), 0, data, bytes32(0), bytes32(0));
        assertEq(factory.executor(), bob);
    }
}
