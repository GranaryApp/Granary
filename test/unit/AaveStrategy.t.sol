// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {AaveLendingStrategy} from "../../src/strategies/AaveLendingStrategy.sol";
import {MockAavePool, MockAToken} from "../mocks/Mocks.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract AaveStrategyTest is GranaryBase {
    Silo internal silo;
    MockAToken internal aToken;
    MockAavePool internal aavePool;
    AaveLendingStrategy internal aave;

    function setUp() public override {
        super.setUp();
        aToken = new MockAToken(address(weth));
        aavePool = new MockAavePool(IERC20(address(weth)), aToken);
        aave = new AaveLendingStrategy(address(weth), address(aavePool), address(aToken));
        for (uint8 profile = 0; profile < 6; profile++) {
            factory.setStrategyApproval(profile, address(aave), true, 2000);
        }
        silo = _createWethSilo(alice, 2);
        _depositWeth(silo, alice, 10 ether);
    }

    function test_Aave_DepositWithdrawAll() public {
        vm.prank(executor);
        silo.deploy(address(aave), 2 ether);
        assertEq(aave.balanceOf(address(silo)), 2 ether);
        assertEq(aave.scaledPerSilo(address(silo)), 2 ether);
        vm.prank(alice);
        silo.recall(address(aave), 0.5 ether);
        assertEq(aave.balanceOf(address(silo)), 1.5 ether);
        vm.prank(alice);
        silo.recallAll();
        assertEq(aave.balanceOf(address(silo)), 0);
        assertEq(silo.deployed(), 0);
        assertEq(weth.balanceOf(address(silo)), 10 ether);
    }

    function test_Aave_YieldAccruesToSilo() public {
        vm.prank(executor);
        silo.deploy(address(aave), 2 ether);
        // Simulate 10% income growth: index 1.0 -> 1.1 (ray).
        aavePool.setIndex(1.1e27);
        // Fund the pool so the extra 0.2 ether of value is actually payable.
        vm.deal(address(this), 1 ether);
        weth.deposit{value: 1 ether}();
        assertTrue(weth.transfer(address(aavePool), 1 ether));
        assertApproxEqAbs(aave.balanceOf(address(silo)), 2.2 ether, 2);
        vm.prank(alice);
        silo.recallAll();
        assertApproxEqAbs(silo.principal(), 10.2 ether, 2);
        assertEq(silo.deployed(), 0);
    }

    function test_Aave_TwoSilosIsolated() public {
        Silo other = _createWethSilo(bob, 2);
        _depositWeth(other, bob, 10 ether);
        vm.prank(executor);
        silo.deploy(address(aave), 2 ether);
        vm.prank(executor);
        other.deploy(address(aave), 1 ether);
        aavePool.setIndex(1.1e27);
        vm.deal(address(this), 1 ether);
        weth.deposit{value: 1 ether}();
        assertTrue(weth.transfer(address(aavePool), 1 ether));
        vm.prank(alice);
        silo.recallAll();
        assertApproxEqAbs(weth.balanceOf(address(silo)), 10.2 ether, 2);
        assertApproxEqAbs(aave.balanceOf(address(other)), 1.1 ether, 2);
        vm.prank(bob);
        other.recallAll();
        assertApproxEqAbs(weth.balanceOf(address(other)), 10.1 ether, 2);
    }

    function test_Aave_NonSiloCallerReverts() public {
        vm.prank(attacker);
        vm.expectRevert(AaveLendingStrategy.NotSiloCaller.selector);
        aave.deposit(address(silo), 1);
    }

    function test_Aave_ConstructorAssetMismatchReverts() public {
        MockAToken wrong = new MockAToken(address(usdg));
        vm.expectRevert(AaveLendingStrategy.VaultAssetMismatch.selector);
        new AaveLendingStrategy(address(weth), address(aavePool), address(wrong));
    }

    function test_Aave_RecallFullPosition() public {
        vm.prank(executor);
        silo.deploy(address(aave), 2 ether);
        vm.prank(alice);
        silo.recall(address(aave), 2 ether);
        assertEq(aave.balanceOf(address(silo)), 0);
        assertEq(silo.deployed(), 0);
        assertEq(weth.balanceOf(address(silo)), 10 ether);
    }
}
