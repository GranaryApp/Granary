// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script} from "forge-std/Script.sol";
import {AaveLendingStrategy} from "../src/strategies/AaveLendingStrategy.sol";

/// @notice Deploys the WETH Aave (LayerBank) lending strategy on Robinhood Chain.
contract DeployAaveStrategy is Script {
    address internal constant WETH = 0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73;
    address internal constant POOL = 0x433e21dC2BF027910B1635653c2Eb630bC7dAD43; // LayerBank V3 Pool
    address internal constant ATOKEN = 0xd94b08633ac67224C8E63b1949DB29b250dBe3B8; // lRobWETH

    function run() external returns (AaveLendingStrategy strategy) {
        vm.startBroadcast();
        strategy = new AaveLendingStrategy(WETH, POOL, ATOKEN);
        vm.stopBroadcast();
    }
}
