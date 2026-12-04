// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {LendingStrategy} from "../../src/strategies/LendingStrategy.sol";
import {LiquidityStrategy} from "../../src/strategies/LiquidityStrategy.sol";
import {TwapOracle} from "../../src/oracles/TwapOracle.sol";
import {MockPool, MockVault} from "../mocks/Mocks.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @notice Minimal Silo stand-in exposing only `factory()` for _checkSilo tests.
contract MockSiloForStrategy {
    address public factoryAddr;

    constructor(address factory_) {
        factoryAddr = factory_;
    }

    function factory() external view returns (address) {
        return factoryAddr;
    }
}

/// @notice Minimal factory stand-in exposing only `isSilo()` for _checkSilo tests.
contract MockFactoryForStrategy {
    bool public registered = true;

    function setRegistered(bool registered_) external {
        registered = registered_;
    }

    function isSilo(address) external view returns (bool) {
        return registered;
    }
}

/// @notice ERC20 whose transferFrom reports success but moves nothing, used to
///         exercise the `received == 0` defensive checks in strategies.
contract ZeroTransferToken {
    mapping(address account => uint256 balance) public balanceOf;
    mapping(address owner => mapping(address spender => uint256 amount)) public allowance;

    function decimals() external pure returns (uint8) {
        return 6;
    }

    function totalSupply() external pure returns (uint256) {
        return 0;
    }

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address, uint256) external pure returns (bool) {
        return true;
    }

    function transferFrom(address, address, uint256) external pure returns (bool) {
        return true;
    }
}

/// @notice Branch-coverage tests for LendingStrategy and LiquidityStrategy:
///         defensive reverts and both sides of every guard condition.
contract BranchCoverageStrategiesTest is GranaryBase {
    Silo internal silo;

    function setUp() public override {
        super.setUp();
        silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
    }

    // ---------------------------------------------------------------
    // LendingStrategy
    // ---------------------------------------------------------------

    function test_Lending_ConstructorZeroAssetReverts() public {
        vm.expectRevert(LendingStrategy.ZeroAddress.selector);
        new LendingStrategy(address(0), address(mockVault));
    }

    function test_Lending_ConstructorZeroVaultReverts() public {
        vm.expectRevert(LendingStrategy.ZeroAddress.selector);
        new LendingStrategy(address(usdg), address(0));
    }

    function test_Lending_DepositZeroSiloReverts() public {
        vm.expectRevert(LendingStrategy.ZeroAddress.selector);
        lending.deposit(address(0), 1);
    }

    function test_Lending_DepositZeroAmountReverts() public {
        vm.prank(address(silo));
        vm.expectRevert(LendingStrategy.ZeroAmount.selector);
        lending.deposit(address(silo), 0);
    }

    function test_Lending_DepositReceivedZeroReverts() public {
        ZeroTransferToken zeroToken = new ZeroTransferToken();
        MockVault zeroVault = new MockVault(IERC20(address(zeroToken)));
        LendingStrategy zeroLending = new LendingStrategy(address(zeroToken), address(zeroVault));
        MockFactoryForStrategy mockFactory = new MockFactoryForStrategy();
        MockSiloForStrategy mockSilo = new MockSiloForStrategy(address(mockFactory));
        zeroToken.mint(address(mockSilo), 100);
        vm.prank(address(mockSilo));
        vm.expectRevert(LendingStrategy.ZeroAmount.selector);
        zeroLending.deposit(address(mockSilo), 100);
    }

    function test_Lending_WithdrawZeroAmountReverts() public {
        vm.prank(address(silo));
        vm.expectRevert(LendingStrategy.ZeroAmount.selector);
        lending.withdraw(address(silo), 0);
    }

    function test_Lending_WithdrawNoPositionReturnsZero() public {
        vm.prank(address(silo));
        uint256 returned = lending.withdraw(address(silo), 100 * ONE_USDG);
        assertEq(returned, 0);
        assertEq(lending.sharesPerSilo(address(silo)), 0);
    }

    function test_Lending_WithdrawAllNoPositionReturnsZero() public {
        vm.prank(address(silo));
        uint256 returned = lending.withdrawAll(address(silo));
        assertEq(returned, 0);
    }

    function test_Lending_WithdrawMoreThanPositionCapsToShares() public {
        vm.prank(executor);
        silo.deploy(address(lending), 200 * ONE_USDG);
        assertEq(lending.sharesPerSilo(address(silo)), 200 * ONE_USDG);
        uint256 siloBefore = usdg.balanceOf(address(silo));
        vm.prank(address(silo));
        uint256 returned = lending.withdraw(address(silo), 1e30);
        assertEq(returned, 200 * ONE_USDG);
        assertEq(lending.sharesPerSilo(address(silo)), 0);
        assertEq(usdg.balanceOf(address(silo)), siloBefore + 200 * ONE_USDG);
    }

    function test_Lending_CheckSiloFactoryZeroReverts() public {
        MockSiloForStrategy mockSilo = new MockSiloForStrategy(address(0));
        vm.prank(address(mockSilo));
        vm.expectRevert(LendingStrategy.NotRegisteredSilo.selector);
        lending.deposit(address(mockSilo), 1);
    }

    function test_Lending_CheckSiloUnregisteredReverts() public {
        MockFactoryForStrategy mockFactory = new MockFactoryForStrategy();
        mockFactory.setRegistered(false);
        MockSiloForStrategy mockSilo = new MockSiloForStrategy(address(mockFactory));
        vm.prank(address(mockSilo));
        vm.expectRevert(LendingStrategy.NotRegisteredSilo.selector);
        lending.deposit(address(mockSilo), 1);
    }

    // ---------------------------------------------------------------
    // LiquidityStrategy: constructor guards
    // ---------------------------------------------------------------

    function _newLiquidity(
        address usdg_,
        address weth_,
        address pool_,
        address router_,
        address positionManager_,
        address oracle_
    ) internal returns (LiquidityStrategy) {
        return new LiquidityStrategy(
            usdg_, weth_, pool_, router_, positionManager_, oracle_, -887272, 887272, 100, 100, 1e30
        );
    }

    function test_Liquidity_ConstructorZeroAddressesRevert() public {
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        _newLiquidity(address(0), address(weth), address(pool), address(router), address(positionManager), address(oracle));
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        _newLiquidity(address(usdg), address(0), address(pool), address(router), address(positionManager), address(oracle));
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        _newLiquidity(address(usdg), address(weth), address(0), address(router), address(positionManager), address(oracle));
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        _newLiquidity(address(usdg), address(weth), address(pool), address(0), address(positionManager), address(oracle));
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        _newLiquidity(address(usdg), address(weth), address(pool), address(router), address(0), address(oracle));
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        _newLiquidity(address(usdg), address(weth), address(pool), address(router), address(positionManager), address(0));
    }

    function test_Liquidity_ConstructorWrongPoolTokensRevert() public {
        MockPool wrongPool = new MockPool(address(stockA), address(usdg), 100, SQRT_PRICE_X96, POOL_TICK);
        vm.expectRevert(LiquidityStrategy.PoolMismatch.selector);
        _newLiquidity(address(usdg), address(weth), address(wrongPool), address(router), address(positionManager), address(oracle));
    }

    function test_Liquidity_ConstructorWrongPoolFeeReverts() public {
        MockPool wrongFeePool = new MockPool(address(weth), address(usdg), 500, SQRT_PRICE_X96, POOL_TICK);
        vm.expectRevert(LiquidityStrategy.PoolMismatch.selector);
        _newLiquidity(address(usdg), address(weth), address(wrongFeePool), address(router), address(positionManager), address(oracle));
    }

    // ---------------------------------------------------------------
    // LiquidityStrategy: entry guards
    // ---------------------------------------------------------------

    function test_Liquidity_DepositZeroSiloReverts() public {
        vm.expectRevert(LiquidityStrategy.ZeroAddress.selector);
        liquidity.deposit(address(0), 1);
    }

    function test_Liquidity_DepositZeroAmountReverts() public {
        vm.prank(address(silo));
        vm.expectRevert(LiquidityStrategy.ZeroAmount.selector);
        liquidity.deposit(address(silo), 0);
    }

    function test_Liquidity_WithdrawZeroAmountReverts() public {
        vm.prank(address(silo));
        vm.expectRevert(LiquidityStrategy.ZeroAmount.selector);
        liquidity.withdraw(address(silo), 0);
    }

    function test_Liquidity_WithdrawNoPositionReturnsZero() public {
        vm.prank(address(silo));
        uint256 returned = liquidity.withdraw(address(silo), 100 * ONE_USDG);
        assertEq(returned, 0);
    }

    function test_Liquidity_BalanceOfNoPositionIsZero() public {
        assertEq(liquidity.balanceOf(address(silo)), 0);
        assertEq(liquidity.tokenIdPerSilo(address(silo)), 0);
    }

    function test_Liquidity_CheckSiloFactoryZeroReverts() public {
        MockSiloForStrategy mockSilo = new MockSiloForStrategy(address(0));
        vm.prank(address(mockSilo));
        vm.expectRevert(LiquidityStrategy.NotRegisteredSilo.selector);
        liquidity.deposit(address(mockSilo), 1);
    }

    function test_Liquidity_DepositReceivedZeroReverts() public {
        ZeroTransferToken zeroToken = new ZeroTransferToken();
        MockPool zeroPool = new MockPool(address(weth), address(zeroToken), 100, SQRT_PRICE_X96, POOL_TICK);
        TwapOracle zeroOracle = new TwapOracle(address(zeroPool));
        LiquidityStrategy zeroLiquidity = new LiquidityStrategy(
            address(zeroToken),
            address(weth),
            address(zeroPool),
            address(router),
            address(positionManager),
            address(zeroOracle),
            -887272,
            887272,
            100,
            100,
            1e30
        );
        MockFactoryForStrategy mockFactory = new MockFactoryForStrategy();
        MockSiloForStrategy mockSilo = new MockSiloForStrategy(address(mockFactory));
        zeroToken.mint(address(mockSilo), 100);
        vm.prank(address(mockSilo));
        vm.expectRevert(LiquidityStrategy.ZeroAmount.selector);
        zeroLiquidity.deposit(address(mockSilo), 100);
    }

    // ---------------------------------------------------------------
    // LiquidityStrategy: exit paths
    // ---------------------------------------------------------------

    function test_Liquidity_WithdrawAtLeastValueExitsFully() public {
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(liquidity), 200 * ONE_USDG);
        assertTrue(liquidity.balanceOf(address(silo)) > 0);
        router.setRate(1, 500_000_000);
        vm.prank(address(silo));
        uint256 returned = liquidity.withdraw(address(silo), 1e30);
        assertTrue(returned > 0);
        assertEq(liquidity.balanceOf(address(silo)), 0);
    }

    function test_Liquidity_WithdrawTinyAmountRemovesOneLiquidity() public {
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(liquidity), 200 * ONE_USDG);
        uint256 tokenId = liquidity.tokenIdPerSilo(address(silo));
        (,,,,,,, uint128 liquidityBefore,,,,) = positionManager.positions(tokenId);
        // Inflate the spot estimate so the proportional share of 1 wei rounds
        // to zero liquidity and the strategy falls back to removing 1 unit.
        pool.setSqrtPriceX96(uint160((1 << 96) * 100));
        router.setRate(10_000, 1);
        vm.prank(address(silo));
        uint256 returned = liquidity.withdraw(address(silo), 1);
        (,,,,,,, uint128 liquidityAfter,,,,) = positionManager.positions(tokenId);
        assertEq(liquidityAfter, liquidityBefore - 1);
        // The mock's proportional amounts for 1 unit of liquidity round to
        // zero, so nothing is paid out; the branch under test is the
        // liquidity decrement above.
        assertEq(returned, 0);
    }

    function test_Liquidity_DepositOneWeiCoversZeroMinimums() public {
        // swapAmount = 0, WETH side desired = 0 -> _minimum(0) = 0; USDG side
        // desired = 1 -> _minimum(1) rounds to 0 and is floored to 1.
        vm.prank(executor);
        silo.deploy(address(liquidity), 1);
        assertTrue(liquidity.tokenIdPerSilo(address(silo)) != 0);
        // The spot estimate of 1 unit of liquidity rounds to zero.
        assertEq(liquidity.balanceOf(address(silo)), 0);
    }

    function test_Liquidity_SwapZeroEstimateRevertsZeroMinimum() public {
        pool.setSqrtPriceX96(0);
        vm.prank(executor);
        vm.expectRevert(LiquidityStrategy.ZeroMinimum.selector);
        silo.deploy(address(liquidity), 200 * ONE_USDG);
    }

    // ---------------------------------------------------------------
    // LiquidityStrategy: token order + tick math ranges
    // ---------------------------------------------------------------

    function test_Liquidity_UsdgIsToken0BalanceOf() public {
        // sqrtPrice 2^96 (1:1 raw price) keeps the swap estimate non-zero for
        // the USDG-first token order.
        MockPool usdgFirstPool = new MockPool(address(usdg), address(weth), 100, uint160(1 << 96), POOL_TICK);
        TwapOracle usdgFirstOracle = new TwapOracle(address(usdgFirstPool));
        LiquidityStrategy usdgFirst = new LiquidityStrategy(
            address(usdg),
            address(weth),
            address(usdgFirstPool),
            address(router),
            address(positionManager),
            address(usdgFirstOracle),
            -887272,
            887272,
            100,
            100,
            1e30
        );
        assertTrue(usdgFirst.usdgIsToken0());
        factory.setStrategyApproval(2, address(usdgFirst), true, 2000);
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(usdgFirst), 200 * ONE_USDG);
        assertTrue(usdgFirst.tokenIdPerSilo(address(silo)) != 0);
        assertTrue(usdgFirst.balanceOf(address(silo)) > 0);
    }

    function test_Liquidity_TickMathBitsAndRangeBranches() public {
        // absTick 161302 has bits 0x2, 0x4, 0x10, 0x200, 0x400, 0x1000,
        // 0x2000, 0x4000, 0x20000 set, exercising every TickMath multiplier
        // branch the default full-range ticks miss.
        MockPool rangePool = new MockPool(address(weth), address(usdg), 100, uint160(1 << 96), 0);
        TwapOracle rangeOracle = new TwapOracle(address(rangePool));
        LiquidityStrategy ranged = new LiquidityStrategy(
            address(usdg),
            address(weth),
            address(rangePool),
            address(router),
            address(positionManager),
            address(rangeOracle),
            -161302,
            161302,
            100,
            100,
            1e30
        );
        factory.setStrategyApproval(2, address(ranged), true, 2000);
        router.setRate(500_000_000, 1);
        vm.prank(executor);
        silo.deploy(address(ranged), 200 * ONE_USDG);
        // Spot (tick 0) inside the range: both-sided amount estimate.
        assertTrue(ranged.balanceOf(address(silo)) > 0);
        // Spot below the range: token0-only estimate.
        rangePool.setSqrtPriceX96(SQRT_PRICE_X96);
        assertTrue(ranged.balanceOf(address(silo)) > 0);
        // Spot above the range: token1-only estimate.
        rangePool.setSqrtPriceX96(type(uint160).max / 2);
        assertTrue(ranged.balanceOf(address(silo)) > 0);
    }
}
