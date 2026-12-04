// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script} from "forge-std/Script.sol";

interface IWETH {
    function deposit() external payable;
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

interface ISwapRouter02 {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}

interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

interface IGranaryFactory {
    function createSilo(address asset, uint8 profileId) external returns (address silo);
}

interface ISilo {
    function deposit(uint256 amount) external;
    function deploy(address strategy, uint256 amount) external;
    function principal() external view returns (uint256);
    function deployed() external view returns (uint256);
    function free() external view returns (uint256);
}

/// @notice One-off live test: wrap ETH -> swap to USDG -> create USDG vault -> deposit 10 -> deploy 2 to Lending.
contract UsdgVaultTest is Script {
    address internal constant WETH = 0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73;
    address internal constant USDG = 0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168;
    address internal constant ROUTER = 0xCaf681a66D020601342297493863E78C959E5cb2;
    address internal constant FACTORY = 0x8d20e71fEF5B08A95C0c944Ba16425E591274794;
    address internal constant LENDING = 0x7648e6843548eE5c29A0c8901A128563Bc656621;

    uint256 internal constant SWAP_IN = 0.0065 ether;
    uint256 internal constant MIN_OUT = 10_500_000; // 10.5 USDG (6 decimals)
    uint256 internal constant DEPOSIT = 10_000_000; // 10 USDG
    uint256 internal constant DEPLOY = 2_000_000; // 2 USDG = 20%

    function run() external {
        vm.startBroadcast();
        address me = msg.sender;

        IWETH(WETH).deposit{value: SWAP_IN}();
        IWETH(WETH).approve(ROUTER, SWAP_IN);
        uint256 out = ISwapRouter02(ROUTER).exactInputSingle(
            ISwapRouter02.ExactInputSingleParams({
                tokenIn: WETH,
                tokenOut: USDG,
                fee: 100,
                recipient: me,
                amountIn: SWAP_IN,
                amountOutMinimum: MIN_OUT,
                sqrtPriceLimitX96: 0
            })
        );
        require(out >= DEPOSIT, "swap out too low");

        address vault = IGranaryFactory(FACTORY).createSilo(USDG, 0);
        IERC20(USDG).approve(vault, DEPOSIT);
        ISilo(vault).deposit(DEPOSIT);
        ISilo(vault).deploy(LENDING, DEPLOY);

        require(ISilo(vault).principal() == DEPOSIT, "principal mismatch");
        require(ISilo(vault).deployed() == DEPLOY, "deployed mismatch");
        vm.stopBroadcast();
    }
}
