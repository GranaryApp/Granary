// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {GranaryFactory} from "../../src/GranaryFactory.sol";
import {MockStrategy} from "../mocks/Mocks.sol";
import {IStrategy} from "../../src/strategies/IStrategy.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @notice Strategy mock that reports a wrong accepted amount.
contract BadAcceptStrategy is IStrategy {
    using SafeERC20 for IERC20;

    address public immutable assetToken;

    constructor(address asset_) {
        assetToken = asset_;
    }

    function asset() external view returns (address) {
        return assetToken;
    }

    function deposit(address silo, uint256 amount) external returns (uint256) {
        IERC20(assetToken).safeTransferFrom(silo, address(this), amount);
        return amount + 1;
    }

    function withdraw(address, uint256) external pure returns (uint256) {
        return 0;
    }

    function withdrawAll(address) external pure returns (uint256) {
        return 0;
    }

    function balanceOf(address) external pure returns (uint256) {
        return 0;
    }
}

/// @notice Owner contract that rejects native ETH.
contract RejectingOwner {
    Silo public silo;

    function createSilo(GranaryFactory factory, address weth) external {
        silo = Silo(payable(factory.createSilo(weth, 2)));
    }

    function depositETH() external {
        silo.depositETH{value: 1 ether}();
    }

    function withdrawETH(uint256 amount) external {
        silo.withdrawETH(amount);
    }

    receive() external payable {
        revert("no ETH");
    }
}

contract SiloTest is GranaryBase {
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        silo = _createUsdgSilo(alice, 2);
    }

    function test_Deposit_HappyPath() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        assertEq(silo.principal(), 100 * ONE_USDG);
        assertEq(silo.free(), 100 * ONE_USDG);
        assertEq(usdg.balanceOf(address(silo)), 100 * ONE_USDG);
    }

    function test_Deposit_BelowMinimumReverts() public {
        vm.startPrank(alice);
        usdg.approve(address(silo), TEN_USDG - 1);
        vm.expectRevert(Silo.BelowMinimum.selector);
        silo.deposit(TEN_USDG - 1);
        vm.stopPrank();
    }

    function test_Deposit_ZeroReverts() public {
        vm.prank(alice);
        vm.expectRevert(Silo.ZeroAmount.selector);
        silo.deposit(0);
    }

    function test_Deposit_OnlyOwner() public {
        vm.startPrank(bob);
        usdg.approve(address(silo), 100 * ONE_USDG);
        vm.expectRevert(Silo.NotOwner.selector);
        silo.deposit(100 * ONE_USDG);
        vm.stopPrank();
    }

    function test_Deposit_SiloCapEnforced() public {
        factory.setCaps(address(usdg), 150 * ONE_USDG, 0);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.startPrank(alice);
        usdg.approve(address(silo), 100 * ONE_USDG);
        vm.expectRevert(Silo.AboveSiloCap.selector);
        silo.deposit(100 * ONE_USDG);
        vm.stopPrank();
    }

    function test_DepositETH_WrapsToWeth() public {
        Silo wethSilo = _createWethSilo(alice, 2);
        vm.prank(alice);
        wethSilo.depositETH{value: 1 ether}();
        assertEq(wethSilo.principal(), 1 ether);
        assertEq(weth.balanceOf(address(wethSilo)), 1 ether);
    }

    function test_DepositETH_RevertsOnUsdgSilo() public {
        vm.prank(alice);
        vm.expectRevert(Silo.NotNativeSilo.selector);
        silo.depositETH{value: 1 ether}();
    }

    function test_Withdraw_FreeOnlyToOwner() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.ExceedsFree.selector);
        silo.withdraw(81 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.WithdrawBreachesCap.selector);
        silo.withdraw(80 * ONE_USDG);
        vm.prank(alice);
        silo.recallAll();
        uint256 balanceBefore = usdg.balanceOf(alice);
        vm.prank(alice);
        silo.withdraw(100 * ONE_USDG);
        assertEq(usdg.balanceOf(alice), balanceBefore + 100 * ONE_USDG);
        assertEq(silo.principal(), 0);
    }

    function test_Withdraw_OnlyOwner() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(bob);
        vm.expectRevert(Silo.NotOwner.selector);
        silo.withdraw(1);
        vm.prank(executor);
        vm.expectRevert(Silo.NotOwner.selector);
        silo.withdraw(1);
    }

    function test_WithdrawETH_UnwrapsToOwner() public {
        Silo wethSilo = _createWethSilo(alice, 2);
        vm.prank(alice);
        wethSilo.depositETH{value: 1 ether}();
        uint256 balanceBefore = alice.balance;
        vm.prank(alice);
        wethSilo.withdrawETH(0.4 ether);
        assertEq(alice.balance, balanceBefore + 0.4 ether);
        assertEq(wethSilo.principal(), 0.6 ether);
    }

    function test_Deploy_CapEnforced() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        assertEq(silo.maxDeployable(), 20 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.ExceedsCap.selector);
        silo.deploy(address(mockStrategyUsdg), 21 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        assertEq(silo.deployed(), 20 * ONE_USDG);
        assertEq(silo.deployedPerStrategy(address(mockStrategyUsdg)), 20 * ONE_USDG);
        assertEq(silo.maxDeployable(), 0);
    }

    function test_Deploy_PerStrategyWeightEnforced() public {
        factory.setStrategyApproval(2, address(mockStrategyUsdg), true, 1000);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.ExceedsStrategyWeight.selector);
        silo.deploy(address(mockStrategyUsdg), 11 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 10 * ONE_USDG);
    }

    function test_Deploy_UnapprovedStrategyReverts() public {
        MockStrategy other = new MockStrategy(address(usdg));
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.StrategyNotApproved.selector);
        silo.deploy(address(other), 10 * ONE_USDG);
    }

    function test_Deploy_AssetMismatchReverts() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.StrategyAssetMismatch.selector);
        silo.deploy(address(mockStrategyWeth), 10 * ONE_USDG);
    }

    function test_Deploy_OnlyExecutor() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.NotExecutor.selector);
        silo.deploy(address(mockStrategyUsdg), 10 * ONE_USDG);
    }

    function test_Deploy_TooManyStrategiesReverts() public {
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
        for (uint256 i = 0; i < 8; i++) {
            MockStrategy extra = new MockStrategy(address(usdg));
            factory.setStrategyApproval(2, address(extra), true, 2000);
            vm.prank(executor);
            silo.deploy(address(extra), ONE_USDG);
        }
        MockStrategy ninth = new MockStrategy(address(usdg));
        factory.setStrategyApproval(2, address(ninth), true, 2000);
        vm.prank(executor);
        vm.expectRevert(Silo.TooManyStrategies.selector);
        silo.deploy(address(ninth), ONE_USDG);
    }

    function test_Recall_PartialAndAll() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        vm.prank(alice);
        silo.recall(address(mockStrategyUsdg), 5 * ONE_USDG);
        assertEq(silo.deployed(), 15 * ONE_USDG);
        vm.prank(alice);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        assertEq(silo.free(), 100 * ONE_USDG);
    }

    function test_Recall_ExceedsDeployedReverts() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.ExceedsDeployed.selector);
        silo.recall(address(mockStrategyUsdg), 1);
    }

    function test_Recall_EarningsFoldIntoPrincipal() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        mockStrategyUsdg.setReturnBps(11_000);
        vm.prank(alice);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        assertEq(silo.principal(), 102 * ONE_USDG);
        vm.prank(alice);
        silo.withdraw(102 * ONE_USDG);
    }

    function test_Recall_RevokedStrategyStillRecalls() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        factory.setStrategyApproval(2, address(mockStrategyUsdg), false, 0);
        vm.prank(alice);
        silo.recallAll();
        assertEq(silo.deployed(), 0);
        vm.prank(executor);
        vm.expectRevert(Silo.StrategyNotApproved.selector);
        silo.deploy(address(mockStrategyUsdg), ONE_USDG);
    }

    function test_CreditAndClaimYield() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        usdg.mint(address(this), 50 * ONE_USDG);
        usdg.approve(address(reserve), 50 * ONE_USDG);
        reserve.fund(address(usdg), 50 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.NotExecutor.selector);
        silo.creditYield(10 * ONE_USDG);
        vm.prank(executor);
        silo.creditYield(10 * ONE_USDG);
        assertEq(silo.creditedYield(), 10 * ONE_USDG);
        vm.prank(bob);
        vm.expectRevert(Silo.NotOwner.selector);
        silo.claimYield();
        vm.prank(alice);
        silo.claimYield();
        assertEq(silo.creditedYield(), 0);
        vm.prank(alice);
        vm.expectRevert(Silo.NoYield.selector);
        silo.claimYield();
    }

    function test_ClaimSchedule_WeeklyAndMonthly() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        usdg.mint(address(this), 100 * ONE_USDG);
        usdg.approve(address(reserve), 100 * ONE_USDG);
        reserve.fund(address(usdg), 100 * ONE_USDG);
        vm.prank(alice);
        silo.setClaimSchedule(Silo.ClaimSchedule.Weekly);
        vm.prank(executor);
        silo.creditYield(10 * ONE_USDG);
        vm.prank(alice);
        silo.claimYield();
        vm.prank(executor);
        silo.creditYield(10 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.ClaimTooEarly.selector);
        silo.claimYield();
        vm.warp(block.timestamp + 7 days);
        vm.prank(alice);
        silo.claimYield();
        vm.prank(alice);
        silo.setClaimSchedule(Silo.ClaimSchedule.Monthly);
        vm.prank(executor);
        silo.creditYield(10 * ONE_USDG);
        vm.prank(alice);
        vm.expectRevert(Silo.ClaimTooEarly.selector);
        silo.claimYield();
        vm.warp(block.timestamp + 30 days);
        vm.prank(alice);
        silo.claimYield();
    }

    function test_Pause_BlocksDepositAndDeployOnly() public {
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        silo.deploy(address(mockStrategyUsdg), 20 * ONE_USDG);
        usdg.mint(address(this), 50 * ONE_USDG);
        usdg.approve(address(reserve), 50 * ONE_USDG);
        reserve.fund(address(usdg), 50 * ONE_USDG);
        vm.prank(executor);
        silo.creditYield(10 * ONE_USDG);
        vm.prank(guardian);
        factory.setDepositsPaused(true);
        vm.startPrank(alice);
        usdg.approve(address(silo), 10 * ONE_USDG);
        vm.expectRevert(Silo.DepositsPaused.selector);
        silo.deposit(10 * ONE_USDG);
        vm.stopPrank();
        vm.prank(executor);
        vm.expectRevert(Silo.DepositsPaused.selector);
        silo.deploy(address(mockStrategyUsdg), ONE_USDG);
        vm.prank(alice);
        silo.recallAll();
        vm.prank(alice);
        silo.withdraw(100 * ONE_USDG);
        vm.prank(alice);
        silo.claimYield();
    }

    function test_StrayEthReverts() public {
        vm.prank(alice);
        (bool success,) = address(silo).call{value: 1 ether}("");
        assertFalse(success);
    }

    function test_Initialize_TwiceReverts() public {
        vm.expectRevert();
        silo.initialize(alice, address(usdg), address(weth), 2, 2000, address(factory));
    }

    function test_Implementation_CannotInitialize() public {
        Silo impl = new Silo();
        vm.expectRevert();
        impl.initialize(alice, address(usdg), address(weth), 2, 2000, address(factory));
    }

    function test_Deploy_AcceptedMismatchReverts() public {
        BadAcceptStrategy bad = new BadAcceptStrategy(address(usdg));
        factory.setStrategyApproval(2, address(bad), true, 2000);
        _depositUsdg(silo, alice, 100 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.StrategyAcceptedMismatch.selector);
        silo.deploy(address(bad), 10 * ONE_USDG);
    }

    function test_CreditYield_ReserveNotSetReverts() public {
        Silo impl = new Silo();
        GranaryFactory bareFactory =
            new GranaryFactory(address(this), address(impl), address(weth), address(usdg), executor, guardian);
        vm.prank(alice);
        Silo bareSilo = Silo(payable(bareFactory.createSilo(address(usdg), 2)));
        vm.startPrank(alice);
        usdg.approve(address(bareSilo), 100 * ONE_USDG);
        bareSilo.deposit(100 * ONE_USDG);
        vm.stopPrank();
        vm.prank(executor);
        vm.expectRevert(Silo.ReserveNotSet.selector);
        bareSilo.creditYield(1);
    }

    function test_WithdrawETH_SendFailureReverts() public {
        RejectingOwner rejecting = new RejectingOwner();
        rejecting.createSilo(factory, address(weth));
        vm.deal(address(rejecting), 1 ether);
        rejecting.depositETH();
        vm.expectRevert(Silo.EthSendFailed.selector);
        rejecting.withdrawETH(0.5 ether);
    }

    function test_Version() public view {
        assertEq(silo.VERSION(), 1);
    }
}
