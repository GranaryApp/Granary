// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {GranaryFactory} from "../src/GranaryFactory.sol";
import {Silo} from "../src/Silo.sol";
import {YieldReserve} from "../src/YieldReserve.sol";

/// @notice Deploys a new Silo implementation (loss-accounting fix) and a new
///         GranaryFactory pointing at it, reusing the live strategies.
/// @dev Deployer is the initial owner so it can wire approvals in one run;
///      ownership is then transferred to the Safe (Ownable2Step: the Safe
///      must call acceptOwnership on both contracts afterwards).
contract DeployFactoryV2 is Script {
    address internal constant WETH = 0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73;
    address internal constant USDG = 0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168;
    address internal constant LENDING = 0x7648e6843548eE5c29A0c8901A128563Bc656621;
    address internal constant LIQUIDITY = 0x15057c7F67D8063be7210a5C5b5a6Cf2f3f3FF03;
    address internal constant AAVE_LENDING = 0xc4b5357534af8aBD365a60C17AC53BF8bc2962Bc;
    uint16 internal constant STRATEGY_CAP_BPS = 2000;

    function run() external {
        address owner = vm.envAddress("GRANARY_OWNER"); // Safe 2-of-3
        address executor = vm.envAddress("GRANARY_EXECUTOR"); // Granary Tech wallet
        address guardian = vm.envAddress("GRANARY_GUARDIAN"); // Granary Tech wallet
        uint256 deployerKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);
        address siloImpl = address(new Silo());
        address factory = address(new GranaryFactory(deployer, siloImpl, WETH, USDG, executor, guardian));
        address reserve = address(new YieldReserve(deployer));

        YieldReserve(reserve).setFactory(factory);
        GranaryFactory f = GranaryFactory(factory);
        f.setYieldReserve(reserve);
        for (uint8 profile = 0; profile < 6; profile++) {
            f.setStrategyApproval(profile, LENDING, true, STRATEGY_CAP_BPS);
            f.setStrategyApproval(profile, LIQUIDITY, true, STRATEGY_CAP_BPS);
            f.setStrategyApproval(profile, AAVE_LENDING, true, STRATEGY_CAP_BPS);
        }

        f.transferOwnership(owner);
        YieldReserve(reserve).transferOwnership(owner);
        vm.stopBroadcast();

        console2.log("SiloImplV2", siloImpl);
        console2.log("GranaryFactoryV2", factory);
        console2.log("YieldReserveV2", reserve);
    }
}
