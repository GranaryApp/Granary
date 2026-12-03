// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {GranaryFactory} from "../src/GranaryFactory.sol";
import {Silo} from "../src/Silo.sol";
import {YieldReserve} from "../src/YieldReserve.sol";
import {GranaryTimelock} from "../src/governance/GranaryTimelock.sol";
import {TwapOracle} from "../src/oracles/TwapOracle.sol";
import {LendingStrategy} from "../src/strategies/LendingStrategy.sol";
import {LiquidityStrategy} from "../src/strategies/LiquidityStrategy.sol";
import {SheafBasket} from "../src/sheaf/SheafBasket.sol";
import {SheafFactory} from "../src/sheaf/SheafFactory.sol";

/// @notice Deploys the Granary Silos/Sheaves protocol on Robinhood Chain (4663).
/// @dev External addresses were verified on chain (see deployments/robinhood-chain.json)
///      and are re-checked by the constructors at deploy time.
contract DeploySilos is Script {
    // Verified externals (Robinhood Chain mainnet, chain 4663)
    address internal constant WETH = 0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73;
    address internal constant USDG = 0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168;
    address internal constant POOL_WETH_USDG_FEE100 = 0x52e65B17fB6E5BA00Ed806f37Afcd2DaA50271Ca;
    address internal constant MORPHO_STEAKHOUSE_USDG = 0xBeEff033F34C046626B8D0A041844C5d1A5409dd;
    address internal constant SWAP_ROUTER_02 = 0xCaf681a66D020601342297493863E78C959E5cb2;
    address internal constant POSITION_MANAGER = 0x73991a25C818Bf1f1128dEAaB1492D45638DE0D3;

    // Stock Token allow-list (verified on chain)
    address internal constant AAPL = 0xaF3D76f1834A1d425780943C99Ea8A608f8a93f9;
    address internal constant TSLA = 0x322F0929c4625eD5bAd873c95208D54E1c003b2d;
    address internal constant NVDA = 0xd0601CE157Db5bdC3162BbaC2a2C8aF5320D9EEC;
    address internal constant SPY = 0x117cc2133c37B721F49dE2A7a74833232B3B4C0C;

    // LiquidityStrategy params (same values as the test fixture)
    int24 internal constant TICK_LOWER = -887272;
    int24 internal constant TICK_UPPER = 887272;
    uint24 internal constant MAX_DEVIATION_TICKS = 100;
    uint16 internal constant MAX_SLIPPAGE_BPS = 100;
    uint256 internal constant VOLUME_CAP_PER_WINDOW = 1e30;
    uint16 internal constant STRATEGY_CAP_BPS = 2000; // 20% per profile

    struct Deployed {
        address siloImpl;
        address factory;
        address reserve;
        address oracle;
        address lending;
        address liquidity;
        address basketImpl;
        address sheafFactory;
        address timelock;
    }

    function run() external {
        address owner = vm.envAddress("GRANARY_OWNER"); // Safe 2-of-3
        address executor = vm.envAddress("GRANARY_EXECUTOR"); // Granary Tech wallet
        address guardian = vm.envAddress("GRANARY_GUARDIAN"); // Granary Tech wallet
        address feeRecipient = vm.envAddress("GRANARY_FEE_RECIPIENT"); // Granary Tech wallet
        uint256 deployerKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);
        Deployed memory d = _deploy(deployer, executor, guardian, feeRecipient);
        _wire(d, deployer, owner);
        vm.stopBroadcast();

        console2.log("SiloImpl", d.siloImpl);
        console2.log("GranaryFactory", d.factory);
        console2.log("YieldReserve", d.reserve);
        console2.log("TwapOracle", d.oracle);
        console2.log("LendingStrategy", d.lending);
        console2.log("LiquidityStrategy", d.liquidity);
        console2.log("SheafBasketImpl", d.basketImpl);
        console2.log("SheafFactory", d.sheafFactory);
        console2.log("GranaryTimelock", d.timelock);
    }

    function _deploy(address deployer, address executor, address guardian, address feeRecipient)
        internal
        returns (Deployed memory d)
    {
        // Deployer is the initial owner so it can wire everything in one run;
        // ownership is transferred to the Safe in _wire (Ownable2Step:
        // the Safe must call acceptOwnership afterwards).
        d.siloImpl = address(new Silo());
        d.factory = address(new GranaryFactory(deployer, d.siloImpl, WETH, USDG, executor, guardian));
        d.reserve = address(new YieldReserve(deployer));
        d.oracle = address(new TwapOracle(POOL_WETH_USDG_FEE100));
        d.lending = address(new LendingStrategy(USDG, MORPHO_STEAKHOUSE_USDG));
        d.liquidity = address(
            new LiquidityStrategy(
                USDG,
                WETH,
                POOL_WETH_USDG_FEE100,
                SWAP_ROUTER_02,
                POSITION_MANAGER,
                d.oracle,
                TICK_LOWER,
                TICK_UPPER,
                MAX_DEVIATION_TICKS,
                MAX_SLIPPAGE_BPS,
                VOLUME_CAP_PER_WINDOW
            )
        );
        d.basketImpl = address(new SheafBasket());
        address[] memory allowlist = new address[](4);
        allowlist[0] = AAPL;
        allowlist[1] = TSLA;
        allowlist[2] = NVDA;
        allowlist[3] = SPY;
        d.sheafFactory = address(new SheafFactory(deployer, d.basketImpl, feeRecipient, allowlist));
    }

    function _wire(Deployed memory d, address deployer, address owner) internal {
        YieldReserve(d.reserve).setFactory(d.factory);
        GranaryFactory factory = GranaryFactory(d.factory);
        factory.setYieldReserve(d.reserve);
        for (uint8 profile = 0; profile < 6; profile++) {
            factory.setStrategyApproval(profile, d.lending, true, STRATEGY_CAP_BPS);
            factory.setStrategyApproval(profile, d.liquidity, true, STRATEGY_CAP_BPS);
        }

        address[] memory proposers = new address[](1);
        proposers[0] = owner;
        address[] memory executors = new address[](1);
        executors[0] = owner;
        d.timelock = address(new GranaryTimelock(proposers, executors, owner));
        deployer; // silence unused warning; deployer owns until transfer below

        // Hand ownership to the Safe (pending until the Safe accepts).
        factory.transferOwnership(owner);
        YieldReserve(d.reserve).transferOwnership(owner);
        SheafFactory(d.sheafFactory).transferOwnership(owner);
    }
}
