import { defineChain, getAddress, isAddress, type Address } from "viem";

const network = process.env.NEXT_PUBLIC_NETWORK === "mainnet" ? "mainnet" : "testnet";

const explorerUrl = (process.env.NEXT_PUBLIC_EXPLORER_URL ?? "").replace(/\/+$/, "");

const multicall3 = process.env.NEXT_PUBLIC_MULTICALL3;
const multicallContracts =
  multicall3 && isAddress(multicall3) ? { multicall3: { address: getAddress(multicall3) } } : undefined;

export const robinhoodChain = defineChain({
  id: network === "mainnet" ? 4663 : 46630,
  name: network === "mainnet" ? "Robinhood Chain" : "Robinhood Chain Testnet",
  nativeCurrency: { name: "Ether", symbol: "ETH", decimals: 18 },
  rpcUrls: {
    default: {
      http: [
        network === "mainnet"
          ? "https://rpc.mainnet.chain.robinhood.com"
          : "https://rpc.testnet.chain.robinhood.com",
      ],
    },
  },
  blockExplorers: explorerUrl ? { default: { name: "Blockscout", url: explorerUrl } } : undefined,
  contracts: multicallContracts,
  testnet: network !== "mainnet",
});

function readAddress(value: string | undefined): Address | undefined {
  return value && isAddress(value) ? getAddress(value) : undefined;
}

const maybeAddresses = {
  factory: readAddress(process.env.NEXT_PUBLIC_GRANARY_FACTORY),
  yieldReserve: readAddress(process.env.NEXT_PUBLIC_YIELD_RESERVE),
  twapOracle: readAddress(process.env.NEXT_PUBLIC_TWAP_ORACLE),
  lendingStrategy: readAddress(process.env.NEXT_PUBLIC_LENDING_STRATEGY),
  liquidityStrategy: readAddress(process.env.NEXT_PUBLIC_LIQUIDITY_STRATEGY),
  sheafFactory: readAddress(process.env.NEXT_PUBLIC_SHEAF_FACTORY),
  timelock: readAddress(process.env.NEXT_PUBLIC_GRANARY_TIMELOCK),
  weth: readAddress(process.env.NEXT_PUBLIC_WETH),
  usdg: readAddress(process.env.NEXT_PUBLIC_USDG),
  stockAapl: readAddress(process.env.NEXT_PUBLIC_STOCK_AAPL),
  stockTsla: readAddress(process.env.NEXT_PUBLIC_STOCK_TSLA),
  stockNvda: readAddress(process.env.NEXT_PUBLIC_STOCK_NVDA),
  stockSpy: readAddress(process.env.NEXT_PUBLIC_STOCK_SPY),
};

/** Names of required contract variables that are missing or invalid. */
export const missingConfig: string[] = Object.entries(maybeAddresses)
  .filter(([, value]) => value === undefined)
  .map(([key]) => key);

const ZERO: Address = "0x0000000000000000000000000000000000000000";

/** Contract addresses. Values are the zero address when misconfigured; the UI shows a warning instead. */
export const addresses = {
  factory: maybeAddresses.factory ?? ZERO,
  yieldReserve: maybeAddresses.yieldReserve ?? ZERO,
  twapOracle: maybeAddresses.twapOracle ?? ZERO,
  lendingStrategy: maybeAddresses.lendingStrategy ?? ZERO,
  liquidityStrategy: maybeAddresses.liquidityStrategy ?? ZERO,
  sheafFactory: maybeAddresses.sheafFactory ?? ZERO,
  timelock: maybeAddresses.timelock ?? ZERO,
  weth: maybeAddresses.weth ?? ZERO,
  usdg: maybeAddresses.usdg ?? ZERO,
} as const;

export const isConfigured = missingConfig.length === 0;

/**
 * Fixed protocol and external addresses on Robinhood Chain mainnet.
 * Single source for pages and hooks; update here only.
 */
export const externalAddresses = {
  aaveStrategy: "0xc4b5357534af8aBD365a60C17AC53BF8bc2962Bc" as Address,
  siloImpl: "0xd1F317dCE23Fc9C430Dc0039c2427EE8bb5Ab7E5" as Address,
  sheafImpl: "0x4948c56daA996F91aF8635AF083a4aDA6dB55358" as Address,
  protocolSafe: "0xf128e7c11ac38a718b5f404803ae0f937824bc4d" as Address,
  /** GDUO index (AAPL 50% + NVDA 50%), a SheafBasket clone created by SheafFactory. */
  gduo: "0xc563D76f17C9b2481576bc98fFB993070802a3bD" as Address,
  morphoVault: "0xBeEff033F34C046626B8D0A041844C5d1A5409dd" as Address,
  layerBankPool: "0x433e21dC2BF027910B1635653c2Eb630bC7dAD43" as Address,
  layerBankWethToken: "0xd94b08633ac67224C8E63b1949DB29b250dBe3B8" as Address,
  uniswapPool: "0x52e65B17fB6E5BA00Ed806f37Afcd2DaA50271Ca" as Address,
  /** Uniswap V3 on Robinhood Chain (official Uniswap deployment docs, verified on-chain 2026-12-04). */
  uniswapSwapRouter02: "0xCaf681a66D020601342297493863E78C959E5cb2" as Address,
  uniswapQuoterV2: "0x33e885ed0ec9bf04ecfb19341582aadcb4c8a9e7" as Address,
} as const;

/** Deploy cap enforced by the factory (compile-time constant, verified on-chain 2 Dec 2026: 2000 bps). */
export const DEPLOY_CAP_BPS = 2000;

export const walletConnectProjectId = process.env.NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID ?? "";

export const links = {
  github: process.env.NEXT_PUBLIC_GITHUB_URL ?? "",
  contactEmail: process.env.NEXT_PUBLIC_CONTACT_EMAIL ?? "support@usegranary.app",
  x: process.env.NEXT_PUBLIC_X_URL ?? "",
};

/** Assets a Silo can hold. WETH Silos accept native ETH deposits. */
export const SILO_ASSETS = [
  { address: addresses.weth, symbol: "ETH", name: "Ether (via WETH)", decimals: 18, native: true },
  { address: addresses.usdg, symbol: "USDG", name: "Global Dollar", decimals: 6, native: false },
] as const;

export type SiloAsset = (typeof SILO_ASSETS)[number];

export function assetByAddress(address: string): SiloAsset | undefined {
  return SILO_ASSETS.find((asset) => asset.address.toLowerCase() === address.toLowerCase());
}

/** Allow-listed Robinhood Stock Tokens that can go into a Sheaf basket. */
export const STOCK_TOKENS = [
  { address: maybeAddresses.stockAapl ?? ZERO, symbol: "AAPL", name: "Apple · Robinhood Token", decimals: 18 },
  { address: maybeAddresses.stockTsla ?? ZERO, symbol: "TSLA", name: "Tesla · Robinhood Token", decimals: 18 },
  { address: maybeAddresses.stockNvda ?? ZERO, symbol: "NVDA", name: "NVIDIA · Robinhood Token", decimals: 18 },
  { address: maybeAddresses.stockSpy ?? ZERO, symbol: "SPY", name: "SPDR S&P 500 ETF Trust · Robinhood Token", decimals: 18 },
] as const;

export type StockToken = (typeof STOCK_TOKENS)[number];

export function stockByAddress(address: string): StockToken | undefined {
  return STOCK_TOKENS.find((token) => token.address.toLowerCase() === address.toLowerCase());
}

/** Risk profiles. Profiles differ only in the maximum weight of each approved strategy. */
export const PROFILE_COUNT = 6;

export interface RiskProfile {
  name: string;
  description: string;
}

/** Display names and one-line postures for the six profiles. Percentages are the per-strategy max weight. No return figures: yield is never guaranteed. */
export const PROFILES: RiskProfile[] = [
  { name: "Saver", description: "Spreads deployment thinnest: up to 5% of principal in any single strategy, 10% deployed in total at most." },
  { name: "Steady", description: "Up to 8% of principal in any single strategy, 16% deployed in total at most." },
  { name: "Balanced", description: "Up to 11% of principal in any single strategy, 20% deployed in total at most." },
  { name: "Growth", description: "Up to 14% of principal in any single strategy, 20% deployed in total at most." },
  { name: "Bold", description: "Up to 17% of principal in any single strategy, 20% deployed in total at most." },
  { name: "Max Yield", description: "Up to 20% of principal in a single strategy: the entire deployed share can sit in one strategy, so one strategy failure can lose the full deployed 20%." },
];

export function profileLabel(profileId: number): string {
  return PROFILES[profileId]?.name ?? `Profile ${profileId}`;
}

export function explorerAddressUrl(address: string): string | undefined {
  return explorerUrl ? `${explorerUrl}/address/${address}` : undefined;
}

export function explorerTxUrl(hash: string): string | undefined {
  return explorerUrl ? `${explorerUrl}/tx/${hash}` : undefined;
}
