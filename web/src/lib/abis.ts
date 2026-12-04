import { parseAbi } from "viem";

/** Custom errors shared by the Silo and the factory, so viem can decode reverts into names. */
const GRANARY_ERRORS = [
  "error ZeroAddress()",
  "error ZeroAmount()",
  "error NotOwner()",
  "error NotOwnerOrExecutor()",
  "error NotExecutor()",
  "error DepositsPaused()",
  "error BelowMinimum()",
  "error AboveSiloCap()",
  "error AboveGlobalCap()",
  "error ExceedsFree()",
  "error WithdrawBreachesCap()",
  "error ExceedsCap()",
  "error ExceedsStrategyWeight()",
  "error StrategyNotApproved()",
  "error StrategyAssetMismatch()",
  "error StrategyAcceptedMismatch()",
  "error ExceedsDeployed()",
  "error TooManyStrategies()",
  "error NotNativeSilo()",
  "error ReserveNotSet()",
  "error NoYield()",
  "error ClaimTooEarly()",
  "error StrayEth()",
  "error EthSendFailed()",
  "error AssetNotSupported()",
  "error InvalidProfile()",
  "error NotSilo()",
  "error WithdrawExceedsTracked()",
  "error ReentrancyGuardReentrantCall()",
  "error SafeERC20FailedOperation(address token)",
] as const;

/** GranaryFactory — creates Silos and keeps the asset, strategy, and profile registries. */
export const factoryAbi = parseAbi([
  "function createSilo(address asset, uint8 profileId) returns (address silo)",
  "function silosOf(address owner_) view returns (address[])",
  "function totalSilos() view returns (uint256)",
  "function totalPrincipal(address asset) view returns (uint256)",
  "function isAssetSupported(address asset) view returns (bool)",
  "function minDeposit(address asset) view returns (uint256)",
  "function siloCap(address asset) view returns (uint256)",
  "function globalCap(address asset) view returns (uint256)",
  "function depositsPaused() view returns (bool)",
  "function executor() view returns (address)",
  "function guardian() view returns (address)",
  "function owner() view returns (address)",
  "function pendingOwner() view returns (address)",
  "function yieldReserve() view returns (address)",
  "function weth() view returns (address)",
  "function PROFILE_COUNT() view returns (uint8)",
  "function DEPLOY_CAP_BPS() view returns (uint16)",
  "function isStrategyApprovedForProfile(uint8 profileId, address strategy) view returns (bool)",
  "function strategyMaxWeightBps(uint8 profileId, address strategy) view returns (uint16)",
  "event SiloCreated(address indexed owner, address indexed silo, address indexed asset, uint8 profileId, uint16 deployCapBps)",
  ...GRANARY_ERRORS,
]);

/** Silo — one isolated vault per depositor. */
export const siloAbi = parseAbi([
  "function owner() view returns (address)",
  "function asset() view returns (address)",
  "function profileId() view returns (uint8)",
  "function deployCapBps() view returns (uint16)",
  "function minDeposit() view returns (uint256)",
  "function principal() view returns (uint256)",
  "function deployed() view returns (uint256)",
  "function creditedYield() view returns (uint256)",
  "function claimSchedule() view returns (uint8)",
  "function lastClaimAt() view returns (uint256)",
  "function free() view returns (uint256)",
  "function maxDeployable() view returns (uint256)",
  "function strategiesUsedCount() view returns (uint256)",
  "function strategiesUsed(uint256 index) view returns (address)",
  "function deployedPerStrategy(address strategy) view returns (uint256)",
  "function deposit(uint256 amount)",
  "function depositETH() payable",
  "function withdraw(uint256 amount)",
  "function withdrawETH(uint256 amount)",
  "function recall(address strategy, uint256 amount)",
  "function recallAll()",
  "function claimYield()",
  "function setClaimSchedule(uint8 schedule)",
  "event Deposited(uint256 amount)",
  "event Withdrawn(uint256 amount)",
  "event YieldClaimed(uint256 amount)",
  ...GRANARY_ERRORS,
]);

/** SheafFactory — creates fully backed Stock Token baskets. */
export const sheafFactoryAbi = parseAbi([
  "function createBasket(string name, string symbol, address[] tokens, uint16[] weights, uint256[] unitAmounts) returns (address basket)",
  "function basketCount() view returns (uint256)",
  "function baskets(uint256 index) view returns (address)",
  "function isAllowlisted(address token) view returns (bool)",
  "function mintFeeBps() view returns (uint16)",
  "function feeRecipient() view returns (address)",
  "event BasketCreated(address indexed creator, address indexed basket)",
]);

/** SheafBasket — ERC20 basket units, mintable and redeemable in kind. */
export const sheafBasketAbi = parseAbi([
  "function name() view returns (string)",
  "function symbol() view returns (string)",
  "function decimals() view returns (uint8)",
  "function totalSupply() view returns (uint256)",
  "function balanceOf(address account) view returns (uint256)",
  "function mintFeeBps() view returns (uint16)",
  "function constituentCount() view returns (uint256)",
  "function constituentAt(uint256 index) view returns (address token, uint16 weightBps, uint256 unitAmount)",
  "function previewBundle(uint256 units) view returns (uint256[])",
  "function previewUnbundle(uint256 units) view returns (uint256[])",
  "function bundle(uint256 units)",
  "function unbundle(uint256 units)",
  "function owed(address user, address token) view returns (uint256)",
  "function claimOwed(address token)",
  "event Bundled(address indexed user, uint256 units, uint256 feeUnits)",
  "event Unbundled(address indexed user, uint256 units)",
]);

/** YieldReserve — holds pre-funded reward tokens for yield credits. */
export const yieldReserveAbi = parseAbi([
  "function available(address asset) view returns (uint256)",
  "function totalReserved(address asset) view returns (uint256)",
  "function reserved(address silo) view returns (uint256)",
]);

/** IStrategy — common interface for every Granary yield strategy. */
export const strategyAbi = parseAbi([
  "function asset() view returns (address)",
  "function balanceOf(address silo) view returns (uint256)",
]);

/** Minimal ERC20 surface used by the app. */
export const erc20Abi = parseAbi([
  "function name() view returns (string)",
  "function symbol() view returns (string)",
  "function decimals() view returns (uint8)",
  "function balanceOf(address account) view returns (uint256)",
  "function allowance(address owner, address spender) view returns (uint256)",
  "function approve(address spender, uint256 amount) returns (bool)",
]);

/** GranaryTimelock (OpenZeppelin TimelockController) reads used by the live verification panel. */
export const timelockAbi = parseAbi([
  "function getMinDelay() view returns (uint256)",
  "function isOperationReady(bytes32 id) view returns (bool)",
  "function isOperationDone(bytes32 id) view returns (bool)",
  "function getTimestamp(bytes32 id) view returns (uint256)",
]);

/** Uniswap V3 QuoterV2 (quotes via eth_call) and SwapRouter02 exactInputSingle. */
export const quoterV2Abi = parseAbi([
  "function quoteExactInputSingle((address tokenIn, address tokenOut, uint256 amountIn, uint24 fee, uint160 sqrtPriceLimitX96) params) returns (uint256 amountOut, uint160 sqrtPriceX96After, uint32 initializedTicksCrossed, uint256 gasEstimate)",
]);

export const swapRouter02Abi = parseAbi([
  "function exactInputSingle((address tokenIn, address tokenOut, uint24 fee, address recipient, uint256 amountIn, uint256 amountOutMinimum, uint160 sqrtPriceLimitX96) params) payable returns (uint256 amountOut)",
]);
