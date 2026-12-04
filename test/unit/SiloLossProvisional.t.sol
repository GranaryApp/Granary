// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {ResidualStrategy} from "../mocks/Mocks.sol";

/// @notice Covers L-3: LossRealized accounting is unchanged, but a loss
///         booked while the strategy still holds residual value for the Silo
///         is additionally labeled with LossProvisional, and `residualValue`
///         exposes the recoverable remainder to UIs. A reverting strategy
///         balanceOf must never break a recall.
contract SiloLossProvisionalTest is GranaryBase {
    bytes32 internal constant LOSS_TOPIC = keccak256("LossRealized(address,uint256)");
    bytes32 internal constant PROVISIONAL_TOPIC = keccak256("LossProvisional(address,uint256,uint256)");

    ResidualStrategy internal residual;
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        residual = new ResidualStrategy(address(usdg));
        factory.setStrategyApproval(2, address(residual), true, 2000);
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
    }

    function _deploy(address strategy, uint256 amount) internal {
        vm.prank(executor);
        silo.deploy(strategy, amount);
    }

    /// @notice Returns (lossCount, lossSum, provisionalCount, provisionalLoss, provisionalResidual).
    function _scanLogs(Vm.Log[] memory logs)
        internal
        pure
        returns (uint256 lossCount, uint256 lossSum, uint256 provCount, uint256 provLoss, uint256 provResidual)
    {
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics.length == 0) continue;
            if (logs[i].topics[0] == LOSS_TOPIC) {
                lossCount++;
                lossSum += abi.decode(logs[i].data, (uint256));
            } else if (logs[i].topics[0] == PROVISIONAL_TOPIC) {
                provCount++;
                (uint256 loss, uint256 residualValue) = abi.decode(logs[i].data, (uint256, uint256));
                provLoss += loss;
                provResidual += residualValue;
            }
        }
    }

    function test_LossWithResidual_EmitsBothEvents() public {
        _deploy(address(residual), 20 * ONE_USDG);
        residual.setSendBps(5_000); // returns half, keeps half as residual

        vm.recordLogs();
        vm.prank(alice);
        silo.recallAllFrom(address(residual));
        (uint256 lossCount, uint256 lossSum, uint256 provCount, uint256 provLoss, uint256 provResidual) =
            _scanLogs(vm.getRecordedLogs());

        // LossRealized is booked in full, exactly as before the label existed.
        assertEq(lossCount, 1);
        assertEq(lossSum, 10 * ONE_USDG);
        assertEq(provCount, 1);
        assertEq(provLoss, 10 * ONE_USDG);
        assertEq(provResidual, 10 * ONE_USDG);
        assertEq(silo.principal(), 90 * ONE_USDG);
        assertEq(silo.deployedPerStrategy(address(residual)), 0);
        // The view exposes the still-recoverable remainder.
        assertEq(silo.residualValue(address(residual)), 10 * ONE_USDG);
    }

    function test_LossWithoutResidual_OnlyLossRealized() public {
        _deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        mockStrategyUsdg.setReturnBps(5_000); // returns half, keeps nothing

        vm.recordLogs();
        vm.prank(alice);
        silo.recallAllFrom(address(mockStrategyUsdg));
        (uint256 lossCount, uint256 lossSum, uint256 provCount,,) = _scanLogs(vm.getRecordedLogs());

        assertEq(lossCount, 1);
        assertEq(lossSum, 10 * ONE_USDG);
        assertEq(provCount, 0);
        assertEq(silo.principal(), 90 * ONE_USDG);
        assertEq(silo.residualValue(address(mockStrategyUsdg)), 0);
    }

    function test_Earnings_EmitsNeither() public {
        _deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        mockStrategyUsdg.setReturnBps(11_000); // returns 110%, funded by the mock's balance

        vm.recordLogs();
        vm.prank(alice);
        silo.recallAllFrom(address(mockStrategyUsdg));
        (uint256 lossCount,, uint256 provCount,,) = _scanLogs(vm.getRecordedLogs());

        assertEq(lossCount, 0);
        assertEq(provCount, 0);
        assertEq(silo.principal(), 102 * ONE_USDG);
    }

    function test_RevertingBalanceOf_DoesNotBreakRecall() public {
        _deploy(address(residual), 20 * ONE_USDG);
        residual.setSendBps(5_000);
        residual.setRevertOnBalanceOf(true);

        vm.recordLogs();
        vm.prank(alice);
        silo.recallAllFrom(address(residual));
        (uint256 lossCount, uint256 lossSum, uint256 provCount,,) = _scanLogs(vm.getRecordedLogs());

        // The recall succeeds, the loss is booked in full, and the broken
        // residual read is treated as no residual (no provisional label).
        assertEq(lossCount, 1);
        assertEq(lossSum, 10 * ONE_USDG);
        assertEq(provCount, 0);
        assertEq(silo.principal(), 90 * ONE_USDG);
        assertEq(silo.deployed(), 0);
        // The view tolerates the broken read too.
        assertEq(silo.residualValue(address(residual)), 0);
    }

    function test_ResidualValue_ZeroWhileDeployed() public {
        _deploy(address(residual), 20 * ONE_USDG);
        residual.setSendBps(5_000);
        // Still recorded as deployed: the view reports zero even though the
        // strategy holds the full position.
        assertEq(silo.residualValue(address(residual)), 0);

        // Partial recall with a loss: the provisional label fires because the
        // strategy still reports value, but the view stays zero while any
        // amount remains recorded as deployed.
        vm.recordLogs();
        vm.prank(alice);
        silo.recall(address(residual), 10 * ONE_USDG);
        (uint256 lossCount, uint256 lossSum, uint256 provCount, uint256 provLoss, uint256 provResidual) =
            _scanLogs(vm.getRecordedLogs());
        assertEq(lossCount, 1);
        assertEq(lossSum, 5 * ONE_USDG);
        assertEq(provCount, 1);
        assertEq(provLoss, 5 * ONE_USDG);
        assertEq(provResidual, 15 * ONE_USDG);
        assertEq(silo.deployedPerStrategy(address(residual)), 10 * ONE_USDG);
        assertEq(silo.residualValue(address(residual)), 0);
    }

    function test_ProvisionalLoss_RecoveredAsEarningsLater() public {
        _deploy(address(residual), 20 * ONE_USDG);
        residual.setSendBps(5_000);
        vm.prank(alice);
        silo.recallAllFrom(address(residual));
        assertEq(silo.principal(), 90 * ONE_USDG);
        assertEq(silo.residualValue(address(residual)), 10 * ONE_USDG);

        // The strategy can pay out in full now; the residual returns through
        // the earnings path and principal is whole again. The earlier
        // LossRealized amount is never rewritten.
        residual.setSendBps(10_000);
        vm.recordLogs();
        vm.prank(alice);
        silo.recallAll();
        (uint256 lossCount,, uint256 provCount,,) = _scanLogs(vm.getRecordedLogs());
        assertEq(lossCount, 0);
        assertEq(provCount, 0);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(silo.residualValue(address(residual)), 0);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
    }
}
