// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {GranaryFactory} from "../src/GranaryFactory.sol";
import {Silo} from "../src/Silo.sol";
import {YieldReserve} from "../src/YieldReserve.sol";
import {TwapOracle} from "../src/oracles/TwapOracle.sol";
import {LendingStrategy} from "../src/strategies/LendingStrategy.sol";
import {LiquidityStrategy} from "../src/strategies/LiquidityStrategy.sol";
import {SheafBasket} from "../src/sheaf/SheafBasket.sol";
import {SheafFactory} from "../src/sheaf/SheafFactory.sol";
import {
    MockERC20,
    MockWETH,
    MockVault,
    MockStrategy,
    MockPool,
    MockPositionManager,
    MockSwapRouter
} from "./mocks/Mocks.sol";

/// @notice Shared deployment fixture for Granary tests.
/// @dev The test contract acts as the factory owner for convenience. Timelock
///      ownership is exercised in its own test file. The mock pool price is
///      2,000 USDG per WETH in raw token units.
abstract contract GranaryBase is Test {
    uint160 internal constant SQRT_PRICE_X96 = 3543191142285914205922034;
    int24 internal constant POOL_TICK = -200000;
    uint256 internal constant ONE_USDG = 1_000_000;
    uint256 internal constant TEN_USDG = 10_000_000;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal executor = makeAddr("executor");
    address internal guardian = makeAddr("guardian");
    address internal attacker = makeAddr("attacker");
    address internal feeRecipient = makeAddr("feeRecipient");
    address internal safe = makeAddr("safe");

    MockERC20 internal usdg;
    MockWETH internal weth;
    MockERC20 internal stockA;
    MockERC20 internal stockB;
    MockERC20 internal stockC;
    MockPool internal pool;
    MockPositionManager internal positionManager;
    MockSwapRouter internal router;
    MockVault internal mockVault;
    TwapOracle internal oracle;
    YieldReserve internal reserve;
    GranaryFactory internal factory;
    LendingStrategy internal lending;
    LiquidityStrategy internal liquidity;
    MockStrategy internal mockStrategyUsdg;
    MockStrategy internal mockStrategyWeth;
    SheafFactory internal sheafFactory;

    function setUp() public virtual {
        usdg = new MockERC20("Global Dollar", "USDG", 6);
        weth = new MockWETH();
        stockA = new MockERC20("Apple Token", "AAPL", 18);
        stockB = new MockERC20("Tesla Token", "TSLA", 18);
        stockC = new MockERC20("NVIDIA Token", "NVDA", 18);
        pool = new MockPool(address(weth), address(usdg), 100, SQRT_PRICE_X96, POOL_TICK);
        positionManager = new MockPositionManager();
        router = new MockSwapRouter();
        mockVault = new MockVault(usdg);
        oracle = new TwapOracle(address(pool));

        Silo siloImpl = new Silo();
        factory = new GranaryFactory(address(this), address(siloImpl), address(weth), address(usdg), executor, guardian);
        reserve = new YieldReserve(address(this));
        reserve.setFactory(address(factory));
        factory.setYieldReserve(address(reserve));

        lending = new LendingStrategy(address(usdg), address(mockVault));
        liquidity = new LiquidityStrategy(
            address(usdg),
            address(weth),
            address(pool),
            address(router),
            address(positionManager),
            address(oracle),
            -887272,
            887272,
            100,
            100,
            1e30
        );
        mockStrategyUsdg = new MockStrategy(address(usdg));
        mockStrategyWeth = new MockStrategy(address(weth));
        for (uint8 profile = 0; profile < 6; profile++) {
            factory.setStrategyApproval(profile, address(lending), true, 2000);
            factory.setStrategyApproval(profile, address(liquidity), true, 2000);
            factory.setStrategyApproval(profile, address(mockStrategyUsdg), true, 2000);
            factory.setStrategyApproval(profile, address(mockStrategyWeth), true, 2000);
        }

        SheafBasket basketImpl = new SheafBasket();
        address[] memory allowlist = new address[](3);
        allowlist[0] = address(stockA);
        allowlist[1] = address(stockB);
        allowlist[2] = address(stockC);
        sheafFactory = new SheafFactory(address(this), address(basketImpl), feeRecipient, allowlist);

        usdg.mint(alice, 1_000_000 * ONE_USDG);
        usdg.mint(bob, 1_000_000 * ONE_USDG);
        usdg.mint(address(router), 10_000_000 * ONE_USDG);
        usdg.mint(address(mockStrategyUsdg), 1_000_000 * ONE_USDG);
        weth.deposit{value: 1000 ether}();
        assertTrue(weth.transfer(address(router), 500 ether));
        assertTrue(weth.transfer(alice, 100 ether));
        assertTrue(weth.transfer(bob, 100 ether));
        assertTrue(weth.transfer(address(mockStrategyWeth), 100 ether));
        stockA.mint(alice, 1_000_000 ether);
        stockB.mint(alice, 1_000_000 ether);
        stockC.mint(alice, 1_000_000 ether);
        stockA.mint(bob, 1_000_000 ether);
        stockB.mint(bob, 1_000_000 ether);
        stockC.mint(bob, 1_000_000 ether);
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
        vm.deal(attacker, 10 ether);
    }

    function _createUsdgSilo(address user, uint8 profile) internal returns (Silo) {
        vm.prank(user);
        address silo = factory.createSilo(address(usdg), profile);
        return Silo(payable(silo));
    }

    function _createWethSilo(address user, uint8 profile) internal returns (Silo) {
        vm.prank(user);
        address silo = factory.createSilo(address(weth), profile);
        return Silo(payable(silo));
    }

    function _depositUsdg(Silo silo, address user, uint256 amount) internal {
        vm.startPrank(user);
        usdg.approve(address(silo), amount);
        silo.deposit(amount);
        vm.stopPrank();
    }

    function _depositWeth(Silo silo, address user, uint256 amount) internal {
        vm.startPrank(user);
        weth.approve(address(silo), amount);
        silo.deposit(amount);
        vm.stopPrank();
    }

    function _createBasket(address creator) internal returns (SheafBasket) {
        address[] memory tokens = new address[](2);
        tokens[0] = address(stockA);
        tokens[1] = address(stockB);
        uint16[] memory weights = new uint16[](2);
        weights[0] = 6000;
        weights[1] = 4000;
        uint256[] memory unitAmounts = new uint256[](2);
        unitAmounts[0] = 3 ether;
        unitAmounts[1] = 2 ether;
        vm.prank(creator);
        address basket = sheafFactory.createBasket("Test Basket", "TBASK", tokens, weights, unitAmounts);
        return SheafBasket(basket);
    }
}
