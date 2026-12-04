// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {Silo} from "../../src/Silo.sol";
import {GranaryFactory} from "../../src/GranaryFactory.sol";
import {YieldReserve} from "../../src/YieldReserve.sol";
import {TwapOracle} from "../../src/oracles/TwapOracle.sol";
import {SheafBasket} from "../../src/sheaf/SheafBasket.sol";
import {SheafFactory} from "../../src/sheaf/SheafFactory.sol";
import {AaveLendingStrategy} from "../../src/strategies/AaveLendingStrategy.sol";
import {MockAavePool, MockAToken} from "../mocks/Mocks.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @notice Minimal Silo stand-in exposing only `factory()` for _checkSilo tests.
contract BranchMockSilo {
    address public factoryAddr;

    constructor(address factory_) {
        factoryAddr = factory_;
    }

    function factory() external view returns (address) {
        return factoryAddr;
    }
}

/// @notice Minimal factory stand-in exposing only `isSilo()` for _checkSilo tests.
contract BranchMockFactory {
    bool public registered = true;

    function setRegistered(bool registered_) external {
        registered = registered_;
    }

    function isSilo(address) external view returns (bool) {
        return registered;
    }
}

/// @notice ERC20 whose transferFrom reports success but moves nothing, used to
///         exercise the `received == 0` defensive checks.
contract BranchZeroTransferToken {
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

/// @notice ERC20 that delivers one unit less than requested on transferFrom,
///         used to exercise SheafBasket's InsufficientReceived check.
contract BranchFeeToken {
    mapping(address account => uint256 balance) public balanceOf;
    mapping(address owner => mapping(address spender => uint256 amount)) public allowance;

    function decimals() external pure returns (uint8) {
        return 18;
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

    function transfer(address to, uint256 amount) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount - 1;
        return true;
    }
}

/// @notice Pool stand-in with settable observe() cumulatives and spot tick,
///         used to exercise TwapOracle's negative-delta rounding branch.
contract BranchMockPool {
    int56 public cumulative0;
    int56 public cumulative1;
    int24 public spotTick;

    function setCumulatives(int56 cumulative0_, int56 cumulative1_) external {
        cumulative0 = cumulative0_;
        cumulative1 = cumulative1_;
    }

    function setSpotTick(int24 spotTick_) external {
        spotTick = spotTick_;
    }

    function observe(uint32[] calldata) external view returns (int56[] memory tickCumulatives, uint160[] memory) {
        tickCumulatives = new int56[](2);
        tickCumulatives[0] = cumulative0;
        tickCumulatives[1] = cumulative1;
        return (tickCumulatives, new uint160[](2));
    }

    function slot0()
        external
        view
        returns (uint160, int24, uint16, uint16, uint16, uint8, bool)
    {
        return (0, spotTick, 0, 0, 0, 0, true);
    }
}

/// @notice Branch-coverage tests for AaveLendingStrategy, YieldReserve,
///         GranaryFactory, SheafFactory, SheafBasket, Silo and TwapOracle:
///         defensive reverts and both sides of every guard condition.
contract BranchCoverageTest is GranaryBase {
    // ---------------------------------------------------------------
    // AaveLendingStrategy
    // ---------------------------------------------------------------

    function _aaveSetup() internal returns (AaveLendingStrategy aave, Silo silo) {
        MockAToken aToken = new MockAToken(address(weth));
        MockAavePool aavePool = new MockAavePool(IERC20(address(weth)), aToken);
        aave = new AaveLendingStrategy(address(weth), address(aavePool), address(aToken));
        for (uint8 profile = 0; profile < 6; profile++) {
            factory.setStrategyApproval(profile, address(aave), true, 2000);
        }
        silo = _createWethSilo(alice, 2);
        _depositWeth(silo, alice, 10 ether);
    }

    function test_Aave_ConstructorZeroAddressesRevert() public {
        MockAToken aToken = new MockAToken(address(weth));
        MockAavePool aavePool = new MockAavePool(IERC20(address(weth)), aToken);
        vm.expectRevert(AaveLendingStrategy.ZeroAddress.selector);
        new AaveLendingStrategy(address(0), address(aavePool), address(aToken));
        vm.expectRevert(AaveLendingStrategy.ZeroAddress.selector);
        new AaveLendingStrategy(address(weth), address(0), address(aToken));
        vm.expectRevert(AaveLendingStrategy.ZeroAddress.selector);
        new AaveLendingStrategy(address(weth), address(aavePool), address(0));
    }

    function test_Aave_DepositZeroSiloReverts() public {
        (AaveLendingStrategy aave,) = _aaveSetup();
        vm.expectRevert(AaveLendingStrategy.ZeroAddress.selector);
        aave.deposit(address(0), 1);
    }

    function test_Aave_DepositZeroAmountReverts() public {
        (AaveLendingStrategy aave, Silo silo) = _aaveSetup();
        vm.prank(address(silo));
        vm.expectRevert(AaveLendingStrategy.ZeroAmount.selector);
        aave.deposit(address(silo), 0);
    }

    function test_Aave_DepositReceivedZeroReverts() public {
        BranchZeroTransferToken zeroToken = new BranchZeroTransferToken();
        MockAToken aToken = new MockAToken(address(zeroToken));
        MockAavePool aavePool = new MockAavePool(IERC20(address(zeroToken)), aToken);
        AaveLendingStrategy aave = new AaveLendingStrategy(address(zeroToken), address(aavePool), address(aToken));
        BranchMockFactory mockFactory = new BranchMockFactory();
        BranchMockSilo mockSilo = new BranchMockSilo(address(mockFactory));
        zeroToken.mint(address(mockSilo), 100);
        vm.prank(address(mockSilo));
        vm.expectRevert(AaveLendingStrategy.ZeroAmount.selector);
        aave.deposit(address(mockSilo), 100);
    }

    function test_Aave_WithdrawZeroAmountReverts() public {
        (AaveLendingStrategy aave, Silo silo) = _aaveSetup();
        vm.prank(address(silo));
        vm.expectRevert(AaveLendingStrategy.ZeroAmount.selector);
        aave.withdraw(address(silo), 0);
    }

    function test_Aave_WithdrawNoPositionReturnsZero() public {
        (AaveLendingStrategy aave, Silo silo) = _aaveSetup();
        vm.prank(address(silo));
        assertEq(aave.withdraw(address(silo), 1 ether), 0);
        assertEq(aave.scaledPerSilo(address(silo)), 0);
    }

    function test_Aave_WithdrawAllNoPositionReturnsZero() public {
        (AaveLendingStrategy aave, Silo silo) = _aaveSetup();
        vm.prank(address(silo));
        assertEq(aave.withdrawAll(address(silo)), 0);
    }

    function test_Aave_CheckSiloFactoryZeroReverts() public {
        (AaveLendingStrategy aave,) = _aaveSetup();
        BranchMockSilo mockSilo = new BranchMockSilo(address(0));
        vm.prank(address(mockSilo));
        vm.expectRevert(AaveLendingStrategy.NotRegisteredSilo.selector);
        aave.deposit(address(mockSilo), 1);
    }

    function test_Aave_CheckSiloUnregisteredReverts() public {
        (AaveLendingStrategy aave,) = _aaveSetup();
        BranchMockFactory mockFactory = new BranchMockFactory();
        mockFactory.setRegistered(false);
        BranchMockSilo mockSilo = new BranchMockSilo(address(mockFactory));
        vm.prank(address(mockSilo));
        vm.expectRevert(AaveLendingStrategy.NotRegisteredSilo.selector);
        aave.deposit(address(mockSilo), 1);
    }

    // ---------------------------------------------------------------
    // YieldReserve
    // ---------------------------------------------------------------

    function test_Reserve_ConstructorZeroOwnerRevertsInOwnable() public {
        // Ownable's constructor runs before the ZeroAddress check in the body,
        // so the zero-owner case always reverts with OwnableInvalidOwner and
        // the body's ZeroAddress branch is unreachable.
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new YieldReserve(address(0));
    }

    function test_Reserve_SetFactoryZeroReverts() public {
        YieldReserve fresh = new YieldReserve(address(this));
        vm.expectRevert(YieldReserve.ZeroAddress.selector);
        fresh.setFactory(address(0));
    }

    function test_Reserve_FundReceivedZeroReverts() public {
        BranchZeroTransferToken zeroToken = new BranchZeroTransferToken();
        zeroToken.mint(address(this), 100);
        zeroToken.approve(address(reserve), 100);
        vm.expectRevert(YieldReserve.ZeroAmount.selector);
        reserve.fund(address(zeroToken), 100);
    }

    function test_Reserve_CreditZeroAmountReverts() public {
        vm.expectRevert(YieldReserve.ZeroAmount.selector);
        reserve.credit(0);
    }

    function test_Reserve_PayoutZeroOwnerReverts() public {
        vm.expectRevert(YieldReserve.ZeroAddress.selector);
        reserve.payout(address(0), 1);
    }

    function test_Reserve_PayoutZeroAmountReverts() public {
        vm.expectRevert(YieldReserve.ZeroAmount.selector);
        reserve.payout(alice, 0);
    }

    // ---------------------------------------------------------------
    // GranaryFactory
    // ---------------------------------------------------------------

    function test_Factory_ConstructorZeroAddressesRevert() public {
        Silo impl = new Silo();
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        new GranaryFactory(address(this), address(0), address(weth), address(usdg), executor, guardian);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        new GranaryFactory(address(this), address(impl), address(0), address(usdg), executor, guardian);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        new GranaryFactory(address(this), address(impl), address(weth), address(0), executor, guardian);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        new GranaryFactory(address(this), address(impl), address(weth), address(usdg), address(0), guardian);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        new GranaryFactory(address(this), address(impl), address(weth), address(usdg), executor, address(0));
    }

    function test_Factory_ConstructorZeroOwnerRevertsInOwnable() public {
        // As with YieldReserve, Ownable's constructor reverts first; the
        // initialOwner == address(0) operand of the body's check is shadowed.
        Silo impl = new Silo();
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new GranaryFactory(address(0), address(impl), address(weth), address(usdg), executor, guardian);
    }

    function test_Factory_RecordWithdrawNotSiloReverts() public {
        vm.expectRevert(GranaryFactory.NotSilo.selector);
        factory.recordWithdraw(address(usdg), 1);
    }

    function test_Factory_RecordEarningsNotSiloReverts() public {
        vm.expectRevert(GranaryFactory.NotSilo.selector);
        factory.recordEarnings(address(usdg), 1);
    }

    function test_Factory_AdminZeroAssetReverts() public {
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setAssetSupported(address(0), true);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setMinDeposit(address(0), 1);
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setCaps(address(0), 1, 1);
    }

    function test_Factory_SetStrategyApprovalZeroStrategyReverts() public {
        vm.expectRevert(GranaryFactory.ZeroAddress.selector);
        factory.setStrategyApproval(0, address(0), true, 2000);
    }

    // ---------------------------------------------------------------
    // SheafFactory
    // ---------------------------------------------------------------

    function _twoTokens() internal view returns (address[] memory tokens) {
        tokens = new address[](2);
        tokens[0] = address(stockA);
        tokens[1] = address(stockB);
    }

    function _twoWeights() internal pure returns (uint16[] memory weights) {
        weights = new uint16[](2);
        weights[0] = 5000;
        weights[1] = 5000;
    }

    function _twoUnitAmounts() internal pure returns (uint256[] memory unitAmounts) {
        unitAmounts = new uint256[](2);
        unitAmounts[0] = 1 ether;
        unitAmounts[1] = 1 ether;
    }

    function test_SheafFactory_ConstructorZeroAddressesRevert() public {
        SheafBasket impl = new SheafBasket();
        address[] memory allowlist = _twoTokens();
        vm.expectRevert(SheafFactory.ZeroAddress.selector);
        new SheafFactory(address(this), address(0), feeRecipient, allowlist);
        vm.expectRevert(SheafFactory.ZeroAddress.selector);
        new SheafFactory(address(this), address(impl), address(0), allowlist);
    }

    function test_SheafFactory_ConstructorZeroOwnerRevertsInOwnable() public {
        SheafBasket impl = new SheafBasket();
        address[] memory allowlist = _twoTokens();
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new SheafFactory(address(0), address(impl), feeRecipient, allowlist);
    }

    function test_SheafFactory_ConstructorAllowlistZeroReverts() public {
        SheafBasket impl = new SheafBasket();
        address[] memory allowlist = new address[](2);
        allowlist[0] = address(stockA);
        allowlist[1] = address(0);
        vm.expectRevert(SheafFactory.ZeroAddress.selector);
        new SheafFactory(address(this), address(impl), feeRecipient, allowlist);
    }

    function test_SheafFactory_CreateBasketEmptyNameOrSymbolReverts() public {
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("", "SYM", _twoTokens(), _twoWeights(), _twoUnitAmounts());
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("Name", "", _twoTokens(), _twoWeights(), _twoUnitAmounts());
    }

    function test_SheafFactory_CreateBasketLengthMismatchReverts() public {
        uint16[] memory shortWeights = new uint16[](1);
        shortWeights[0] = 10_000;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("Name", "SYM", _twoTokens(), shortWeights, _twoUnitAmounts());
        uint256[] memory shortUnits = new uint256[](1);
        shortUnits[0] = 1 ether;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("Name", "SYM", _twoTokens(), _twoWeights(), shortUnits);
    }

    function test_SheafFactory_CreateBasketZeroTokenOrUnitReverts() public {
        address[] memory tokens = _twoTokens();
        tokens[1] = address(0);
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("Name", "SYM", tokens, _twoWeights(), _twoUnitAmounts());
        uint256[] memory unitAmounts = _twoUnitAmounts();
        unitAmounts[0] = 0;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("Name", "SYM", _twoTokens(), _twoWeights(), unitAmounts);
    }

    function test_SheafFactory_SetAllowlistedZeroReverts() public {
        vm.expectRevert(SheafFactory.ZeroAddress.selector);
        sheafFactory.setAllowlisted(address(0), true);
    }

    // ---------------------------------------------------------------
    // SheafBasket
    // ---------------------------------------------------------------

    function _basketParams() internal view returns (SheafBasket.InitParams memory params) {
        params.name = "Test Basket";
        params.symbol = "TB";
        params.tokens = _twoTokens();
        params.weights = _twoWeights();
        params.unitAmounts = _twoUnitAmounts();
        params.mintFeeBps = 30;
        params.feeRecipient = feeRecipient;
        params.factory = address(sheafFactory);
    }

    function _freshBasket() internal returns (SheafBasket) {
        return SheafBasket(Clones.clone(address(new SheafBasket())));
    }

    function test_Basket_InitializeZeroAddressesRevert() public {
        SheafBasket.InitParams memory params = _basketParams();
        params.feeRecipient = address(0);
        SheafBasket basket = _freshBasket();
        vm.expectRevert(SheafBasket.ZeroAddress.selector);
        basket.initialize(params);
        params = _basketParams();
        params.factory = address(0);
        basket = _freshBasket();
        vm.expectRevert(SheafBasket.ZeroAddress.selector);
        basket.initialize(params);
    }

    function test_Basket_InitializeFeeAboveCapReverts() public {
        SheafBasket.InitParams memory params = _basketParams();
        params.mintFeeBps = 51;
        SheafBasket basket = _freshBasket();
        vm.expectRevert(SheafBasket.FeeAboveCap.selector);
        basket.initialize(params);
    }

    function test_Basket_InitializeInvalidConstituentsRevert() public {
        SheafBasket.InitParams memory params = _basketParams();
        params.tokens = new address[](0);
        params.weights = new uint16[](0);
        params.unitAmounts = new uint256[](0);
        SheafBasket basket = _freshBasket();
        vm.expectRevert(SheafBasket.InvalidConstituents.selector);
        basket.initialize(params);

        params = _basketParams();
        params.weights = new uint16[](1);
        basket = _freshBasket();
        vm.expectRevert(SheafBasket.InvalidConstituents.selector);
        basket.initialize(params);

        params = _basketParams();
        params.unitAmounts = new uint256[](1);
        basket = _freshBasket();
        vm.expectRevert(SheafBasket.InvalidConstituents.selector);
        basket.initialize(params);

        params = _basketParams();
        params.tokens[1] = address(0);
        basket = _freshBasket();
        vm.expectRevert(SheafBasket.InvalidConstituents.selector);
        basket.initialize(params);

        params = _basketParams();
        params.unitAmounts[0] = 0;
        basket = _freshBasket();
        vm.expectRevert(SheafBasket.InvalidConstituents.selector);
        basket.initialize(params);
    }

    function test_Basket_BundleInsufficientReceivedReverts() public {
        BranchFeeToken feeToken = new BranchFeeToken();
        SheafBasket basket = _freshBasket();
        SheafBasket.InitParams memory params = _basketParams();
        params.tokens[0] = address(feeToken);
        basket.initialize(params);
        feeToken.mint(alice, 10 ether);
        stockB.mint(alice, 10 ether);
        vm.startPrank(alice);
        feeToken.approve(address(basket), type(uint256).max);
        stockB.approve(address(basket), type(uint256).max);
        vm.expectRevert(SheafBasket.InsufficientReceived.selector);
        basket.bundle(1 ether);
        vm.stopPrank();
    }

    function test_Basket_UnbundleZeroPayoutSkipsConstituent() public {
        SheafBasket basket = _freshBasket();
        SheafBasket.InitParams memory params = _basketParams();
        params.unitAmounts[0] = 1;
        basket.initialize(params);
        stockA.mint(alice, 10 ether);
        stockB.mint(alice, 10 ether);
        vm.startPrank(alice);
        stockA.approve(address(basket), type(uint256).max);
        stockB.approve(address(basket), type(uint256).max);
        basket.bundle(1 ether);
        uint256 stockABefore = stockA.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        // payout for constituent 0 = 1e17 * 1 / 1e18 = 0 -> skipped.
        basket.unbundle(1e17);
        vm.stopPrank();
        assertEq(stockA.balanceOf(alice), stockABefore);
        assertEq(stockB.balanceOf(alice), stockBBefore + 1e17);
    }

    function test_Basket_UnbundleZeroUnitsReverts() public {
        address basketAddr = sheafFactory.createBasket("Name", "SYM", _twoTokens(), _twoWeights(), _twoUnitAmounts());
        vm.expectRevert(SheafBasket.ZeroAmount.selector);
        SheafBasket(basketAddr).unbundle(0);
    }

    function test_Basket_ApproveZeroSpenderReverts() public {
        address basketAddr = sheafFactory.createBasket("Name", "SYM", _twoTokens(), _twoWeights(), _twoUnitAmounts());
        vm.expectRevert(SheafBasket.ZeroAddress.selector);
        SheafBasket(basketAddr).approve(address(0), 1);
    }

    function test_Basket_TransferZeroAddressReverts() public {
        address basketAddr = sheafFactory.createBasket("Name", "SYM", _twoTokens(), _twoWeights(), _twoUnitAmounts());
        vm.expectRevert(SheafBasket.ZeroAddress.selector);
        SheafBasket(basketAddr).transfer(address(0), 1);
    }

    function test_Basket_TransferMoreThanBalanceReverts() public {
        address basketAddr = sheafFactory.createBasket("Name", "SYM", _twoTokens(), _twoWeights(), _twoUnitAmounts());
        vm.expectRevert(SheafBasket.InsufficientUnits.selector);
        SheafBasket(basketAddr).transfer(alice, 1);
    }

    // ---------------------------------------------------------------
    // Silo
    // ---------------------------------------------------------------

    function test_Silo_InitializeZeroAddressesRevert() public {
        Silo impl = new Silo();
        Silo clone = Silo(payable(Clones.clone(address(impl))));
        vm.expectRevert(Silo.ZeroAddress.selector);
        clone.initialize(address(0), address(usdg), address(weth), 2, 2000, address(factory));
        clone = Silo(payable(Clones.clone(address(impl))));
        vm.expectRevert(Silo.ZeroAddress.selector);
        clone.initialize(alice, address(0), address(weth), 2, 2000, address(factory));
        clone = Silo(payable(Clones.clone(address(impl))));
        vm.expectRevert(Silo.ZeroAddress.selector);
        clone.initialize(alice, address(usdg), address(0), 2, 2000, address(factory));
        clone = Silo(payable(Clones.clone(address(impl))));
        vm.expectRevert(Silo.ZeroAddress.selector);
        clone.initialize(alice, address(usdg), address(weth), 2, 2000, address(0));
    }

    function test_Silo_DepositEthZeroValueReverts() public {
        Silo silo = _createWethSilo(alice, 2);
        vm.prank(alice);
        vm.expectRevert(Silo.ZeroAmount.selector);
        silo.depositETH{value: 0}();
    }

    function test_Silo_WithdrawEthOnUsdgSiloReverts() public {
        Silo silo = _createUsdgSilo(alice, 2);
        vm.prank(alice);
        vm.expectRevert(Silo.NotNativeSilo.selector);
        silo.withdrawETH(1);
    }

    function test_Silo_DeployZeroStrategyAndAmountRevert() public {
        Silo silo = _createUsdgSilo(alice, 2);
        _depositUsdg(silo, alice, 1000 * ONE_USDG);
        vm.prank(executor);
        vm.expectRevert(Silo.ZeroAddress.selector);
        silo.deploy(address(0), 1);
        vm.prank(executor);
        vm.expectRevert(Silo.ZeroAmount.selector);
        silo.deploy(address(lending), 0);
    }

    function test_Silo_DeployExceedsFreeWithOversizedCap() public {
        // GranaryFactory always passes DEPLOY_CAP_BPS = 2000, so under the
        // real factory ExceedsFree can never fire (the cap check binds
        // first). It is reachable only for a Silo initialized directly with
        // a deploy cap above 100%, which this test does to cover the branch.
        Silo impl = new Silo();
        Silo silo = Silo(payable(Clones.clone(address(impl))));
        silo.initialize(alice, address(usdg), address(weth), 2, 20_000, address(factory));
        factory.setStrategyApproval(2, address(mockStrategyUsdg), true, 20_000);
        // principal is storage slot 6 (see `forge inspect Silo storage-layout`).
        vm.store(address(silo), bytes32(uint256(6)), bytes32(uint256(100 * ONE_USDG)));
        vm.prank(executor);
        vm.expectRevert(Silo.ExceedsFree.selector);
        silo.deploy(address(mockStrategyUsdg), 150 * ONE_USDG);
    }

    function test_Silo_RecallZeroStrategyAndAmountRevert() public {
        Silo silo = _createUsdgSilo(alice, 2);
        vm.prank(alice);
        vm.expectRevert(Silo.ZeroAddress.selector);
        silo.recall(address(0), 1);
        vm.prank(alice);
        vm.expectRevert(Silo.ZeroAmount.selector);
        silo.recall(address(lending), 0);
    }

    function test_Silo_CreditYieldZeroAmountReverts() public {
        Silo silo = _createUsdgSilo(alice, 2);
        vm.prank(executor);
        vm.expectRevert(Silo.ZeroAmount.selector);
        silo.creditYield(0);
    }

    function test_Silo_ClaimYieldReserveNotSetReverts() public {
        // A factory whose yield reserve was never set: credited yield can
        // only exist via direct storage manipulation (creditYield itself
        // requires the reserve), so set creditedYield (slot 8) directly.
        Silo impl = new Silo();
        GranaryFactory bareFactory =
            new GranaryFactory(address(this), address(impl), address(weth), address(usdg), executor, guardian);
        vm.prank(alice);
        Silo silo = Silo(payable(bareFactory.createSilo(address(usdg), 2)));
        vm.store(address(silo), bytes32(uint256(8)), bytes32(uint256(100)));
        vm.prank(alice);
        vm.expectRevert(Silo.ReserveNotSet.selector);
        silo.claimYield();
    }

    // ---------------------------------------------------------------
    // TwapOracle
    // ---------------------------------------------------------------

    function test_Oracle_ConstructorZeroPoolReverts() public {
        vm.expectRevert(TwapOracle.ZeroAddress.selector);
        new TwapOracle(address(0));
    }

    function test_Oracle_NegativeDeltaRoundsDown() public {
        BranchMockPool mockPool = new BranchMockPool();
        TwapOracle twapOracle = new TwapOracle(address(mockPool));
        // delta = -1000: average truncates to 0, then rounds down to -1.
        mockPool.setCumulatives(0, -1000);
        (int24 tick, bool stale) = twapOracle.getTwapTick();
        assertEq(tick, -1);
        assertFalse(stale);
        // delta = -3600: exact multiple of the window, no rounding step.
        mockPool.setCumulatives(0, -3600);
        (tick, stale) = twapOracle.getTwapTick();
        assertEq(tick, -2);
        assertFalse(stale);
    }

    function test_Oracle_SpotBelowTwapWithinTolerance() public {
        BranchMockPool mockPool = new BranchMockPool();
        TwapOracle twapOracle = new TwapOracle(address(mockPool));
        mockPool.setCumulatives(0, 3600); // twap tick = 2
        mockPool.setSpotTick(-5); // diff = -7 -> absolute value branch
        (bool within, bool stale) = twapOracle.isSpotWithinTwap(10);
        assertTrue(within);
        assertFalse(stale);
    }
}
