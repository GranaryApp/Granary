// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {SheafBasket} from "../../src/sheaf/SheafBasket.sol";
import {Test} from "forge-std/Test.sol";
import {GranaryFactory} from "../../src/GranaryFactory.sol";

interface IERC20Like {
    function approve(address spender, uint256 amount) external returns (bool);
}

/// @notice Invariant handler acting as owner, executor, attacker, and guardian.
contract GranaryHandler is Test {
    Silo internal silo;
    SheafBasket internal basket;
    address internal usdgToken;
    address internal stockAToken;
    address internal stockBToken;
    address internal factoryAddress;
    address internal strategyAddress;
    address internal alice;
    address internal executor;
    address internal guardian;
    address internal attacker;

    uint256 public ghostDeposited;
    uint256 public ghostWithdrawn;
    bool public ghostAttackerSucceeded;
    uint256 public ghostPausedUnbundleAttempts;
    uint256 public ghostPausedUnbundleSuccesses;

    constructor(
        Silo silo_,
        SheafBasket basket_,
        address usdgToken_,
        address stockAToken_,
        address stockBToken_,
        address factoryAddress_,
        address strategyAddress_,
        address alice_,
        address executor_,
        address guardian_,
        address attacker_
    ) {
        silo = silo_;
        basket = basket_;
        usdgToken = usdgToken_;
        stockAToken = stockAToken_;
        stockBToken = stockBToken_;
        factoryAddress = factoryAddress_;
        strategyAddress = strategyAddress_;
        alice = alice_;
        executor = executor_;
        guardian = guardian_;
        attacker = attacker_;
    }

    function deposit(uint256 amount) external {
        amount = bound(amount, 10_000_000, 100_000 * 1_000_000);
        vm.startPrank(alice);
        IERC20Like(usdgToken).approve(address(silo), amount);
        try silo.deposit(amount) {
            ghostDeposited += amount;
        } catch {}
        vm.stopPrank();
    }

    function withdraw(uint256 amount) external {
        uint256 freeAmount = silo.free();
        if (freeAmount == 0) return;
        amount = bound(amount, 1, freeAmount);
        vm.prank(alice);
        try silo.withdraw(amount) {
            ghostWithdrawn += amount;
        } catch {}
    }

    function deploy(uint256 amount) external {
        uint256 maxDeployable = silo.maxDeployable();
        if (maxDeployable == 0) return;
        amount = bound(amount, 1, maxDeployable);
        vm.prank(executor);
        try silo.deploy(strategyAddress, amount) {} catch {}
    }

    function recall(uint256 amount) external {
        uint256 deployedHere = silo.deployedPerStrategy(strategyAddress);
        if (deployedHere == 0) return;
        amount = bound(amount, 1, deployedHere);
        vm.prank(alice);
        try silo.recall(strategyAddress, amount) {} catch {}
    }

    function recallAll() external {
        vm.prank(alice);
        try silo.recallAll() {} catch {}
    }

    function creditYield(uint256 amount) external {
        amount = bound(amount, 1, 10_000 * 1_000_000);
        vm.prank(executor);
        try silo.creditYield(amount) {} catch {}
    }

    function claimYield() external {
        vm.prank(alice);
        try silo.claimYield() {} catch {}
    }

    function togglePause(bool paused) external {
        vm.prank(guardian);
        try GranaryFactory(factoryAddress).setDepositsPaused(paused) {} catch {}
    }

    function bundle(uint256 units) external {
        units = bound(units, 1, 100 ether);
        uint256[] memory required = basket.previewBundle(units);
        vm.startPrank(alice);
        IERC20Like(stockAToken).approve(address(basket), required[0]);
        IERC20Like(stockBToken).approve(address(basket), required[1]);
        try basket.bundle(units) {} catch {}
        vm.stopPrank();
    }

    function unbundle(uint256 units) external {
        uint256 held = basket.balanceOf(alice);
        if (held == 0) return;
        units = bound(units, 1, held);
        bool paused = GranaryFactory(factoryAddress).depositsPaused();
        if (paused) ghostPausedUnbundleAttempts += 1;
        vm.prank(alice);
        try basket.unbundle(units) {
            if (paused) ghostPausedUnbundleSuccesses += 1;
        } catch {}
    }

    function attackerWithdraw(uint256 amount) external {
        amount = bound(amount, 1, 1_000_000);
        vm.prank(attacker);
        try silo.withdraw(amount) {
            ghostAttackerSucceeded = true;
        } catch {}
    }

    function attackerClaimYield() external {
        vm.prank(attacker);
        try silo.claimYield() {
            ghostAttackerSucceeded = true;
        } catch {}
    }

    function attackerDeploy(uint256 amount) external {
        amount = bound(amount, 1, 1_000_000);
        vm.prank(attacker);
        try silo.deploy(strategyAddress, amount) {
            ghostAttackerSucceeded = true;
        } catch {}
    }
}

contract GranaryInvariantTest is GranaryBase {
    Silo internal silo;
    SheafBasket internal basket;
    GranaryHandler internal handler;
    address internal initialOwner;
    address internal initialAsset;
    uint8 internal initialProfile;
    uint16 internal initialCap;

    function setUp() public override {
        super.setUp();
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
        basket = _createBasket(alice);
        usdg.mint(address(this), 100_000 * ONE_USDG);
        usdg.approve(address(reserve), 100_000 * ONE_USDG);
        reserve.fund(address(usdg), 100_000 * ONE_USDG);
        handler = new GranaryHandler(
            silo,
            basket,
            address(usdg),
            address(stockA),
            address(stockB),
            address(factory),
            address(mockStrategyUsdg),
            alice,
            executor,
            guardian,
            attacker
        );
        initialOwner = silo.owner();
        initialAsset = silo.asset();
        initialProfile = silo.profileId();
        initialCap = silo.deployCapBps();
        targetContract(address(handler));
    }

    function invariant_OnlyOwnerWithdrawsAndClaims() public view {
        assertFalse(handler.ghostAttackerSucceeded());
    }

    function invariant_FundsConservation() public view {
        uint256 inSilo = usdg.balanceOf(address(silo));
        uint256 inStrategy = mockStrategyUsdg.balanceOf(address(silo));
        uint256 initialDeposit = 1000 * ONE_USDG;
        assertEq(inSilo + inStrategy + handler.ghostWithdrawn(), initialDeposit + handler.ghostDeposited());
    }

    function invariant_DeployCap() public view {
        assertLe(silo.deployed(), (silo.principal() * silo.deployCapBps()) / 10_000);
    }

    function invariant_ReserveBacking() public view {
        assertEq(reserve.reserved(address(silo)), silo.creditedYield());
        assertLe(silo.creditedYield(), usdg.balanceOf(address(reserve)));
    }

    function invariant_FactoryZeroBalance() public view {
        assertEq(usdg.balanceOf(address(factory)), 0);
        assertEq(weth.balanceOf(address(factory)), 0);
        assertEq(address(factory).balance, 0);
    }

    function invariant_BasketBacking() public view {
        uint256 supply = basket.totalSupply();
        assertTrue(stockA.balanceOf(address(basket)) >= (supply * 3 ether) / 1e18);
        assertTrue(stockB.balanceOf(address(basket)) >= (supply * 2 ether) / 1e18);
    }

    function invariant_UnbundleNeverPaused() public view {
        assertEq(handler.ghostPausedUnbundleSuccesses(), handler.ghostPausedUnbundleAttempts());
    }

    function invariant_ExecutorBalanceNeverIncreases() public view {
        assertEq(usdg.balanceOf(executor), 0);
        assertEq(weth.balanceOf(executor), 0);
    }

    function invariant_SiloImmutables() public view {
        assertEq(silo.owner(), initialOwner);
        assertEq(silo.asset(), initialAsset);
        assertEq(silo.profileId(), initialProfile);
        assertEq(silo.deployCapBps(), initialCap);
    }
}
