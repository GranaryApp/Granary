// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {IUniswapV3Pool} from "../../src/interfaces/Interfaces.sol";

/// @notice Read-only fork checks against the verified Robinhood Chain addresses.
/// @dev These tests send no transactions. When the RPC endpoint is unreachable
///      the tests skip instead of failing the suite.
contract RobinhoodForkTest is Test {
    address internal constant USDG = 0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168;
    address internal constant WETH = 0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73;
    address internal constant POOL = 0x52e65B17fB6E5BA00Ed806f37Afcd2DaA50271Ca;
    address internal constant MORPHO_VAULT = 0xBeEff033F34C046626B8D0A041844C5d1A5409dd;
    address internal constant AAPL = 0xaF3D76f1834A1d425780943C99Ea8A608f8a93f9;
    address internal constant TSLA = 0x322F0929c4625eD5bAd873c95208D54E1c003b2d;
    address internal constant NVDA = 0xd0601CE157Db5bdC3162BbaC2a2C8aF5320D9EEC;
    address internal constant SPY = 0x117cc2133c37B721F49dE2A7a74833232B3B4C0C;

    function createFork() external {
        vm.createSelectFork("robinhood");
    }

    function testFork_VerifiedAddresses() public {
        try this.createFork() {}
        catch {
            vm.skip(true);
            return;
        }
        assertEq(IERC20Metadata(USDG).decimals(), 6);
        assertEq(IERC20Metadata(WETH).decimals(), 18);
        assertEq(IERC20Metadata(AAPL).decimals(), 18);
        assertEq(IERC20Metadata(TSLA).decimals(), 18);
        assertEq(IERC20Metadata(NVDA).decimals(), 18);
        assertEq(IERC20Metadata(SPY).decimals(), 18);
        IUniswapV3Pool pool = IUniswapV3Pool(POOL);
        assertEq(pool.token0(), WETH);
        assertEq(pool.token1(), USDG);
        assertEq(pool.fee(), 100);
        assertEq(IERC4626(MORPHO_VAULT).asset(), USDG);
        assertTrue(IERC4626(MORPHO_VAULT).totalAssets() > 0);
    }
}
