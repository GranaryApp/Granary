// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Vm} from "forge-std/Vm.sol";
import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {GranaryFactory} from "../../src/GranaryFactory.sol";
import {IStrategy} from "../../src/strategies/IStrategy.sol";
import {IGranaryFactory, ISilo} from "../../src/interfaces/Interfaces.sol";
import {MockStrategy, LyingStrategy, RevertingStrategy} from "../mocks/Mocks.sol";

/// @notice Strategy mock whose per-Silo balance can grow without a Silo deposit,
///         simulating yield that accrues inside the strategy. Used to reach the
///         residual path where a full exit settles zero recorded principal but
///         still returns value.
contract AccruingStrategy is IStrategy {
    using SafeERC20 for IERC20;

    address public immutable assetToken;
    uint256 public returnBps = 10_000;
    mapping(address silo => uint256 amount) public balances;

    error NotSiloCaller();
    error NotRegisteredSilo();

    constructor(address asset_) {
        assetToken = asset_;
    }

    function setReturnBps(uint256 returnBps_) external {
        returnBps = returnBps_;
    }

    /// @notice Credits accrued value to a Silo position. The caller must have
    ///         already funded this contract with the backing tokens.
    function accrue(address silo, uint256 amount) external {
        balances[silo] += amount;
    }

    function asset() external view returns (address) {
        return assetToken;
    }

    function deposit(address silo, uint256 amount) external returns (uint256 accepted) {
        _checkSilo(silo);
        IERC20 token = IERC20(assetToken);
        uint256 balanceBefore = token.balanceOf(address(this));
        token.safeTransferFrom(silo, address(this), amount);
        accepted = token.balanceOf(address(this)) - balanceBefore;
        balances[silo] += accepted;
    }

    function withdraw(address silo, uint256 amount) external returns (uint256 returned) {
        _checkSilo(silo);
        uint256 toReturn = amount > balances[silo] ? balances[silo] : amount;
        balances[silo] -= toReturn;
        returned = (toReturn * returnBps) / 10_000;
        if (returned > 0) {
            IERC20(assetToken).safeTransfer(silo, returned);
        }
    }

    function withdrawAll(address silo) external returns (uint256 returned) {
        _checkSilo(silo);
        uint256 toReturn = balances[silo];
        balances[silo] = 0;
        returned = (toReturn * returnBps) / 10_000;
        if (returned > 0) {
            IERC20(assetToken).safeTransfer(silo, returned);
        }
    }

    function balanceOf(address silo) external view returns (uint256) {
        return balances[silo];
    }

    function _checkSilo(address silo) internal view {
        if (msg.sender != silo) revert NotSiloCaller();
        address factory = ISilo(silo).factory();
        if (factory == address(0) || !IGranaryFactory(factory).isSilo(silo)) revert NotRegisteredSilo();
    }
}

/// @notice Invariant handler driving one Silo against four mock strategies with
///         configurable return fractions, lying reports, reverting exits, and
///         in-strategy accrual. Every recall-type action is verified call by
///         call against the Silo events: the settled amount is read from the
///         deployedPerStrategy delta, the returned amount from the Recalled
///         event, and the LossRealized events must match the shortfall exactly.
contract SiloLossHandler is Test {
    bytes32 internal constant RECALLED_TOPIC = keccak256("Recalled(address,uint256)");
    bytes32 internal constant LOSS_TOPIC = keccak256("LossRealized(address,uint256)");

    Silo internal silo;
    GranaryFactory internal factory;
    address internal usdgToken;
    address internal alice;
    address internal executor;
    address internal guardian;

    MockStrategy internal sMock;
    LyingStrategy internal sLying;
    RevertingStrategy internal sReverting;
    AccruingStrategy internal sAccruing;
    address[4] internal strategies;

    uint256 public ghostDeposited;
    uint256 public ghostWithdrawn;
    uint256 public ghostEarnings;
    uint256 public ghostLosses;
    uint256 public ghostLossesEmitted;
    uint256 public ghostSettled;
    uint256 public ghostReturned;

    struct Snap {
        uint256 principal;
        uint256 deployed;
        uint256 bal;
        uint256[4] per;
    }

    // Snapshots kept in storage to avoid stack pressure from memory structs.
    Snap internal _b;
    Snap internal _a;

    // Scratch space for log parsing, kept in storage to avoid stack pressure.
    uint256[4] internal _recalledAmt;
    bool[4] internal _hasRecalled;
    uint256[4] internal _lossSum;
    uint256[4] internal _lossCount;

    constructor(
        Silo silo_,
        GranaryFactory factory_,
        address usdgToken_,
        address alice_,
        address executor_,
        address guardian_,
        MockStrategy sMock_,
        LyingStrategy sLying_,
        RevertingStrategy sReverting_,
        AccruingStrategy sAccruing_
    ) {
        silo = silo_;
        factory = factory_;
        usdgToken = usdgToken_;
        alice = alice_;
        executor = executor_;
        guardian = guardian_;
        sMock = sMock_;
        sLying = sLying_;
        sReverting = sReverting_;
        sAccruing = sAccruing_;
        strategies = [address(sMock_), address(sLying_), address(sReverting_), address(sAccruing_)];
    }

    bool internal _ghostsInitialized;

    /// @notice Seeds the deposit ghost with the setUp deposit. Callable once.
    function initGhosts(uint256 deposited) external {
        require(!_ghostsInitialized, "already initialized");
        _ghostsInitialized = true;
        ghostDeposited = deposited;
    }

    function strategyAt(uint256 idx) external view returns (address) {
        return strategies[idx];
    }

    // ------------------------------------------------------------- actions

    function deposit(uint256 amount) external {
        amount = bound(amount, 10_000_000, 100_000 * 1_000_000);
        _snapInto(_b);
        vm.startPrank(alice);
        IERC20(usdgToken).approve(address(silo), amount);
        bool ok = true;
        try silo.deposit(amount) {} catch {
            ok = false;
        }
        vm.stopPrank();
        _snapInto(_a);
        if (ok) {
            uint256 received = _a.principal - _b.principal;
            assertEq(_a.bal - _b.bal, received, "deposit balance delta");
            assertEq(_a.deployed, _b.deployed, "deposit deployed unchanged");
            ghostDeposited += received;
        } else {
            _assertUnchanged();
        }
    }

    function withdraw(uint256 amount) external {
        uint256 freeAmount = silo.free();
        if (freeAmount == 0) return;
        amount = bound(amount, 1, freeAmount);
        _snapInto(_b);
        vm.prank(alice);
        bool ok = true;
        try silo.withdraw(amount) {} catch {
            ok = false;
        }
        _snapInto(_a);
        if (ok) {
            uint256 withdrawn = _b.principal - _a.principal;
            assertEq(withdrawn, amount, "withdraw principal delta");
            assertEq(_b.bal - _a.bal, amount, "withdraw balance delta");
            assertEq(_a.deployed, _b.deployed, "withdraw deployed unchanged");
            ghostWithdrawn += withdrawn;
        } else {
            _assertUnchanged();
        }
    }

    function deploy(uint256 stratSeed, uint256 amount) external {
        uint256 idx = bound(stratSeed, 0, 3);
        address s = strategies[idx];
        uint256 maxDep = silo.maxDeployable();
        if (maxDep == 0) return;
        uint256 weightCap = (silo.principal() * factory.strategyMaxWeightBps(2, s)) / 10_000;
        uint256 per = silo.deployedPerStrategy(s);
        if (weightCap <= per) return;
        uint256 headroom = weightCap - per;
        uint256 cap = maxDep < headroom ? maxDep : headroom;
        if (cap == 0) return;
        amount = bound(amount, 1, cap);
        _snapInto(_b);
        vm.prank(executor);
        bool ok = true;
        try silo.deploy(s, amount) {} catch {
            ok = false;
        }
        _snapInto(_a);
        if (ok) {
            assertEq(_a.deployed - _b.deployed, amount, "deploy deployed delta");
            assertEq(_a.per[idx] - _b.per[idx], amount, "deploy per-strategy delta");
            assertEq(_a.principal, _b.principal, "deploy principal unchanged");
            assertEq(_b.bal - _a.bal, amount, "deploy balance delta");
        } else {
            _assertUnchanged();
        }
    }

    function recall(uint256 stratSeed, uint256 amount, bool asExecutor) external {
        uint256 idx = bound(stratSeed, 0, 3);
        address s = strategies[idx];
        uint256 dep = silo.deployedPerStrategy(s);
        if (dep == 0) return;
        amount = bound(amount, 1, dep);
        _snapInto(_b);
        vm.recordLogs();
        vm.prank(asExecutor ? executor : alice);
        bool ok = true;
        try silo.recall(s, amount) {} catch {
            ok = false;
        }
        Vm.Log[] memory logs = vm.getRecordedLogs();
        _verifyRecall(logs, ok, idx, amount, false);
    }

    function recallAllFrom(uint256 stratSeed, bool asExecutor) external {
        uint256 idx = bound(stratSeed, 0, 3);
        address s = strategies[idx];
        _snapInto(_b);
        vm.recordLogs();
        vm.prank(asExecutor ? executor : alice);
        bool ok = true;
        try silo.recallAllFrom(s) {} catch {
            ok = false;
        }
        Vm.Log[] memory logs = vm.getRecordedLogs();
        _verifyRecall(logs, ok, idx, 0, true);
    }

    function recallAll() external {
        _snapInto(_b);
        vm.recordLogs();
        vm.prank(alice);
        bool ok = true;
        try silo.recallAll() {} catch {
            ok = false;
        }
        Vm.Log[] memory logs = vm.getRecordedLogs();
        _verifyRecall(logs, ok, type(uint256).max, 0, true);
    }

    function setReturnBps(uint256 stratSeed, uint256 bps) external {
        bps = bound(bps, 0, 20_000);
        if (stratSeed % 2 == 0) {
            sMock.setReturnBps(bps);
        } else {
            sAccruing.setReturnBps(bps);
        }
    }

    function setLying(uint256 sendBps, uint256 reportBps) external {
        sLying.setBehavior(bound(sendBps, 0, 20_000), bound(reportBps, 0, 20_000));
    }

    function setReverting(bool exitFlag, bool balanceFlag) external {
        sReverting.setRevertOnExit(exitFlag);
        sReverting.setRevertOnBalanceOf(balanceFlag);
    }

    function fundStrategy(uint256 stratSeed, uint256 amount) external {
        uint256 idx = bound(stratSeed, 0, 3);
        amount = bound(amount, 1, 500_000 * 1_000_000);
        // MockERC20 mint is permissionless; reached through the token interface.
        (bool success,) = usdgToken.call(abi.encodeWithSignature("mint(address,uint256)", strategies[idx], amount));
        assertTrue(success, "fund mint");
    }

    function accrue(uint256 amount) external {
        amount = bound(amount, 1, 50_000 * 1_000_000);
        (bool success,) = usdgToken.call(abi.encodeWithSignature("mint(address,uint256)", address(sAccruing), amount));
        assertTrue(success, "accrue mint");
        sAccruing.accrue(address(silo), amount);
    }

    function togglePause(bool paused) external {
        vm.prank(guardian);
        try factory.setDepositsPaused(paused) {} catch {}
    }

    // ---------------------------------------------------------- verification

    /// @dev Verifies one recall-type call against its events and state deltas.
    /// @param onlyIdx The single strategy index for recall/recallAllFrom, or
    ///        type(uint256).max for recallAll.
    /// @param partialAmount The requested amount for a partial recall.
    /// @param full True when every successful exit in this call settles the
    ///        whole recorded position of its strategy.
    function _verifyRecall(Vm.Log[] memory logs, bool ok, uint256 onlyIdx, uint256 partialAmount, bool full)
        internal
    {
        _snapInto(_a);
        if (!ok) {
            _assertUnchanged();
            return;
        }

        for (uint256 i = 0; i < 4; i++) {
            _recalledAmt[i] = 0;
            _hasRecalled[i] = false;
            _lossSum[i] = 0;
            _lossCount[i] = 0;
        }
        for (uint256 i = 0; i < logs.length; i++) {
            Vm.Log memory log = logs[i];
            if (log.emitter != address(silo) || log.topics.length < 2) continue;
            uint256 idx = _indexOf(address(uint160(uint256(log.topics[1]))));
            if (idx == type(uint256).max) continue;
            if (log.topics[0] == RECALLED_TOPIC) {
                _hasRecalled[idx] = true;
                _recalledAmt[idx] = abi.decode(log.data, (uint256));
            } else if (log.topics[0] == LOSS_TOPIC) {
                uint256 loss = abi.decode(log.data, (uint256));
                _lossSum[idx] += loss;
                _lossCount[idx] += 1;
                ghostLossesEmitted += loss;
            }
        }

        uint256 callSettled;
        uint256 callReturned;
        uint256 callEarnings;
        uint256 callLosses;
        for (uint256 i = 0; i < 4; i++) {
            (uint256 settled, uint256 returned, uint256 earn, uint256 loss) =
                _verifyStrategy(i, _b.per[i], _a.per[i], onlyIdx, partialAmount, full);
            callSettled += settled;
            callReturned += returned;
            callEarnings += earn;
            callLosses += loss;
        }

        assertEq(_a.principal + callLosses, _b.principal + callEarnings, "principal delta");
        assertEq(_a.bal, _b.bal + callReturned, "balance delta");
        assertEq(_b.deployed, _a.deployed + callSettled, "deployed delta");
    }

    /// @dev Verifies one strategy's slice of a recall-type call and books ghosts.
    function _verifyStrategy(
        uint256 i,
        uint256 perBefore,
        uint256 perAfter,
        uint256 onlyIdx,
        uint256 partialAmount,
        bool full
    ) internal returns (uint256 settled, uint256 returned, uint256 earn, uint256 loss) {
        assertLe(perAfter, perBefore, "deployedPerStrategy grew during recall");
        settled = perBefore - perAfter;
        if (!_hasRecalled[i]) {
            assertEq(settled, 0, "strategy settled without Recalled event");
            assertEq(_lossSum[i], 0, "LossRealized without recall");
            assertEq(_lossCount[i], 0, "LossRealized count without recall");
            return (0, 0, 0, 0);
        }
        returned = _recalledAmt[i];
        if (onlyIdx != type(uint256).max) {
            assertEq(i, onlyIdx, "recall touched another strategy");
        }
        if (full) {
            assertEq(settled, perBefore, "full exit must settle whole position");
        } else {
            assertEq(settled, partialAmount, "partial recall must settle requested amount");
        }
        loss = settled > returned ? settled - returned : 0;
        earn = returned > settled ? returned - settled : 0;
        assertEq(_lossSum[i], loss, "LossRealized sum must equal shortfall");
        assertEq(_lossCount[i], loss > 0 ? 1 : 0, "LossRealized count");
        ghostSettled += settled;
        ghostReturned += returned;
        ghostEarnings += earn;
        ghostLosses += loss;
    }

    function _snapInto(Snap storage s) internal {
        s.principal = silo.principal();
        s.deployed = silo.deployed();
        s.bal = IERC20(usdgToken).balanceOf(address(silo));
        for (uint256 i = 0; i < 4; i++) {
            s.per[i] = silo.deployedPerStrategy(strategies[i]);
        }
    }

    function _assertUnchanged() internal view {
        assertEq(_a.principal, _b.principal, "reverted call changed principal");
        assertEq(_a.deployed, _b.deployed, "reverted call changed deployed");
        assertEq(_a.bal, _b.bal, "reverted call changed balance");
        for (uint256 i = 0; i < 4; i++) {
            assertEq(_a.per[i], _b.per[i], "reverted call changed per-strategy");
        }
    }

    function _indexOf(address strat) internal view returns (uint256) {
        for (uint256 i = 0; i < 4; i++) {
            if (strategies[i] == strat) return i;
        }
        return type(uint256).max;
    }
}

/// @notice Item 7: LossRealized must report every unit of shortfall exactly
///         once and never fire on a recall that returned at least the settled
///         amount, under arbitrary deposit/deploy/recall/withdraw sequences
///         against strategies that under-return, over-return, lie about the
///         returned amount, revert on exit, or accrue value internally.
contract SiloLossInvariantTest is GranaryBase {
    Silo internal silo;
    SiloLossHandler internal handler;
    address[4] internal strategies;

    function setUp() public override {
        super.setUp();
        MockStrategy sMock = new MockStrategy(address(usdg));
        LyingStrategy sLying = new LyingStrategy(address(usdg));
        RevertingStrategy sReverting = new RevertingStrategy(address(usdg));
        AccruingStrategy sAccruing = new AccruingStrategy(address(usdg));
        strategies = [address(sMock), address(sLying), address(sReverting), address(sAccruing)];
        for (uint256 i = 0; i < 4; i++) {
            factory.setStrategyApproval(2, strategies[i], true, 2000);
            // Pre-fund so strategies can pay returns above 100 percent.
            usdg.mint(strategies[i], 1_000_000 * ONE_USDG);
        }
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
        handler = new SiloLossHandler(silo, factory, address(usdg), alice, executor, guardian, sMock, sLying, sReverting, sAccruing);
        handler.initGhosts(1000 * ONE_USDG);
        targetContract(address(handler));
    }

    /// @notice Every unit of shortfall is emitted as LossRealized, exactly once,
    ///         and nothing is emitted for recalls that returned >= settled.
    function invariant_LossEmittedEqualsComputed() public view {
        assertEq(handler.ghostLossesEmitted(), handler.ghostLosses());
    }

    /// @notice Principal is exactly deposits minus withdrawals plus booked
    ///         earnings minus booked losses.
    function invariant_PrincipalConservation() public view {
        assertEq(
            handler.ghostDeposited() + handler.ghostEarnings(),
            silo.principal() + handler.ghostWithdrawn() + handler.ghostLosses()
        );
    }

    /// @notice Returned minus settled equals earnings minus losses, cumulatively.
    function invariant_ReturnedSettledIdentity() public view {
        assertEq(
            handler.ghostReturned() + handler.ghostLosses(),
            handler.ghostSettled() + handler.ghostEarnings()
        );
    }

    /// @notice Total deployed equals the sum of per-strategy deployed amounts.
    function invariant_DeployedEqualsSum() public view {
        uint256 sum;
        for (uint256 i = 0; i < 4; i++) {
            sum += silo.deployedPerStrategy(strategies[i]);
        }
        assertEq(silo.deployed(), sum);
    }

    /// @notice Deployed never exceeds principal.
    function invariant_DeployedLePrincipal() public view {
        assertLe(silo.deployed(), silo.principal());
    }

    /// @notice Free principal always equals the tokens actually in the Silo.
    function invariant_FreeEqualsBalance() public view {
        assertEq(silo.free(), usdg.balanceOf(address(silo)));
    }

    /// @notice Booked losses never exceed settled principal.
    function invariant_LossNeverExceedsSettled() public view {
        assertLe(handler.ghostLosses(), handler.ghostSettled());
    }

    /// @notice Deterministic drive proving the handler actually books losses and
    ///         earnings, so the invariants above are not vacuously true.
    function test_HandlerBooksLossesAndEarnings() public {
        handler.deploy(0, 200 * ONE_USDG);
        assertGt(silo.deployed(), 0);
        handler.setReturnBps(0, 5_000); // MockStrategy returns half
        handler.recallAll();
        assertGt(handler.ghostLosses(), 0);
        assertEq(handler.ghostLossesEmitted(), handler.ghostLosses());

        handler.deploy(0, 200 * ONE_USDG);
        handler.setReturnBps(0, 15_000); // MockStrategy returns 150 percent
        handler.recallAll();
        assertGt(handler.ghostEarnings(), 0);
        assertEq(handler.ghostLossesEmitted(), handler.ghostLosses());
    }
}
