// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {Silo} from "../../src/Silo.sol";
import {IStrategy} from "../../src/strategies/IStrategy.sol";
import {IGranaryFactory} from "../../src/interfaces/Interfaces.sol";

// ---------------------------------------------------------------- mocks

contract LossToken {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

/// @dev Implements the factory interface the Silo uses. Tracks totalPrincipal like the real
/// factory, including the WithdrawExceedsTracked check.
contract LossFactory is IGranaryFactory {
    address public executor;
    mapping(address => uint256) public totalPrincipal;

    constructor(address executor_) {
        executor = executor_;
    }

    function isSilo(address) external pure returns (bool) {
        return true;
    }

    function yieldReserve() external pure returns (address) {
        return address(0);
    }

    function depositsPaused() external pure returns (bool) {
        return false;
    }

    function isStrategyApprovedForProfile(uint8, address) external pure returns (bool) {
        return true;
    }

    function strategyMaxWeightBps(uint8, address) external pure returns (uint16) {
        return 10_000;
    }

    function minDeposit(address) external pure returns (uint256) {
        return 0;
    }

    function siloCap(address) external pure returns (uint256) {
        return 0;
    }

    function recordDeposit(address asset, uint256 amount) external {
        totalPrincipal[asset] += amount;
    }

    function recordWithdraw(address asset, uint256 amount) external {
        require(amount <= totalPrincipal[asset], "WithdrawExceedsTracked");
        totalPrincipal[asset] -= amount;
    }

    function recordEarnings(address asset, uint256 amount) external {
        totalPrincipal[asset] += amount;
    }
}

/// @dev Strategy that pays back `returnBps` of whatever is withdrawn. The test pre-funds it
/// for returns above 100 percent.
contract LossyStrategy is IStrategy {
    LossToken public immutable token;
    mapping(address => uint256) internal _held;
    uint256 public returnBps = 10_000;

    constructor(LossToken token_) {
        token = token_;
    }

    function setReturnBps(uint256 bps) external {
        returnBps = bps;
    }

    function asset() external view returns (address) {
        return address(token);
    }

    function deposit(address silo, uint256 amount) external returns (uint256 accepted) {
        token.transferFrom(msg.sender, address(this), amount);
        _held[silo] += amount;
        return amount;
    }

    function withdraw(address silo, uint256 amount) external returns (uint256 returned) {
        _held[silo] -= amount;
        returned = (amount * returnBps) / 10_000;
        if (returned != 0) token.transfer(msg.sender, returned);
    }

    function withdrawAll(address silo) external returns (uint256 returned) {
        uint256 amount = _held[silo];
        _held[silo] = 0;
        returned = (amount * returnBps) / 10_000;
        if (returned != 0) token.transfer(msg.sender, returned);
    }

    function balanceOf(address silo) external view returns (uint256) {
        return _held[silo];
    }
}

// ---------------------------------------------------------------- tests

/// @notice Realized strategy losses must reduce principal so the owner can always withdraw
/// what is actually left in the Silo. Several of these tests fail against the deployed
/// _recall (the shortfall stays in `deployed` and WithdrawBreachesCap blocks withdrawal);
/// they pass with the patched _recall.
contract SiloLossAccountingTest is Test {
    uint16 internal constant CAP_BPS = 2_000; // same value the deployed factory snapshots

    address internal owner = makeAddr("owner");
    address internal executor = makeAddr("executor");

    LossToken internal token;
    LossFactory internal factory;
    LossyStrategy internal strategy;
    Silo internal silo;

    function setUp() public {
        token = new LossToken();
        factory = new LossFactory(executor);
        strategy = new LossyStrategy(token);

        Silo implementation = new Silo();
        silo = Silo(payable(Clones.clone(address(implementation))));
        silo.initialize(owner, address(token), makeAddr("weth"), 0, CAP_BPS, address(factory));

        token.mint(owner, 1_000e18);
        vm.startPrank(owner);
        token.approve(address(silo), 100e18);
        silo.deposit(100e18);
        vm.stopPrank();

        vm.prank(executor);
        silo.deploy(address(strategy), 20e18);
    }

    function test_Setup() public view {
        assertEq(silo.principal(), 100e18);
        assertEq(silo.deployed(), 20e18);
        assertEq(silo.free(), 80e18);
        assertEq(factory.totalPrincipal(address(token)), 100e18);
    }

    /// The reported bug: a total loss used to lock all 80 remaining tokens.
    function test_TotalLoss_OwnerCanWithdrawEverythingLeft() public {
        strategy.setReturnBps(0);
        vm.startPrank(owner);
        silo.recallAll();

        assertEq(silo.deployed(), 0);
        assertEq(silo.deployedPerStrategy(address(strategy)), 0);
        assertEq(silo.principal(), 80e18);
        assertEq(factory.totalPrincipal(address(token)), 80e18);

        uint256 before = token.balanceOf(owner);
        silo.withdraw(80e18);
        vm.stopPrank();
        assertEq(token.balanceOf(owner) - before, 80e18);
        assertEq(silo.principal(), 0);
        assertEq(token.balanceOf(address(silo)), 0);
    }

    /// A small loss used to lock four times its size on top of itself.
    function test_SmallLoss_OnlyTheLossIsLost() public {
        strategy.setReturnBps(9_500); // 20 back as 19
        vm.startPrank(owner);
        silo.recallAll();
        assertEq(silo.principal(), 99e18);
        assertEq(silo.deployed(), 0);
        silo.withdraw(99e18);
        vm.stopPrank();
        assertEq(token.balanceOf(address(silo)), 0);
    }

    function test_PartialRecallWithLoss_CapMathStaysCorrect() public {
        strategy.setReturnBps(5_000);
        vm.prank(owner);
        silo.recall(address(strategy), 10e18); // 10 settled, 5 returned, 5 lost

        assertEq(silo.deployedPerStrategy(address(strategy)), 10e18);
        assertEq(silo.deployed(), 10e18);
        assertEq(silo.principal(), 95e18);
        assertEq(silo.free(), 85e18);

        // With 10 still deployed at a 20 percent cap, principal may not drop below 50.
        vm.startPrank(owner);
        vm.expectRevert(Silo.WithdrawBreachesCap.selector);
        silo.withdraw(46e18);
        silo.withdraw(45e18);
        vm.stopPrank();
        assertEq(silo.principal(), 50e18);
    }

    function test_ExactReturn_NoChange() public {
        vm.prank(owner);
        silo.recallAll();
        assertEq(silo.principal(), 100e18);
        assertEq(silo.deployed(), 0);
        assertEq(factory.totalPrincipal(address(token)), 100e18);
    }

    function test_Gain_BookedAsEarnings() public {
        token.mint(address(strategy), 2e18);
        strategy.setReturnBps(11_000); // 20 back as 22
        vm.prank(owner);
        silo.recallAll();
        assertEq(silo.principal(), 102e18);
        assertEq(silo.deployed(), 0);
        assertEq(factory.totalPrincipal(address(token)), 102e18);
    }

    function test_PartialRecallGain_BookedAsEarnings() public {
        token.mint(address(strategy), 1e18);
        strategy.setReturnBps(11_000); // 10 back as 11
        vm.prank(executor);
        silo.recall(address(strategy), 10e18);
        assertEq(silo.deployed(), 10e18);
        assertEq(silo.principal(), 101e18);
    }

    function test_LossEventEmitted() public {
        strategy.setReturnBps(0);
        vm.expectEmit(true, false, false, true, address(silo));
        emit Silo.LossRealized(address(strategy), 20e18);
        vm.prank(owner);
        silo.recallAll();
    }

    /// For any deployment and any outcome, after recallAll the owner can withdraw the full
    /// recorded principal, and that equals the tokens actually in the Silo.
    function testFuzz_AfterRecallAll_PrincipalMatchesBalanceAndIsWithdrawable(uint256 bps) public {
        bps = bound(bps, 0, 20_000);
        token.mint(address(strategy), 20e18); // funds returns up to 200 percent
        strategy.setReturnBps(bps);

        vm.startPrank(owner);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        uint256 p = silo.principal();
        assertEq(p, token.balanceOf(address(silo)));
        assertEq(factory.totalPrincipal(address(token)), p);
        if (p != 0) silo.withdraw(p);
        vm.stopPrank();
        assertEq(token.balanceOf(address(silo)), 0);
    }
}
