"use client";

import { useQuery } from "@tanstack/react-query";
import { createPublicClient, http, parseAbi, type Address } from "viem";
import { usePublicClient } from "wagmi";

import { addresses, externalAddresses, isConfigured } from "@/lib/config";
import { robinhoodChain } from "@/lib/config";

const MORPHO_VAULT: Address = externalAddresses.morphoVault;
const LAYERBANK_POOL: Address = externalAddresses.layerBankPool;

const SECONDS_PER_YEAR = 31_536_000;
const LOOKBACK_SECONDS = 7 * 24 * 60 * 60;
const RAY = 1e27;

const erc4626Abi = parseAbi(["function convertToAssets(uint256 shares) view returns (uint256)"]);

// Aave V3 ReserveData layout. LayerBank uses the same pool interface; only
// currentLiquidityRate (field 3, in ray per second, annualised) is read.
const aavePoolAbi = parseAbi([
  "function getReserveData(address asset) view returns ((uint256 configuration, uint128 liquidityIndex, uint128 currentLiquidityRate, uint128 variableBorrowIndex, uint128 currentVariableBorrowRate, uint128 currentStableBorrowRate, uint40 lastUpdateTimestamp, uint16 id, address aTokenAddress, address stableDebtTokenAddress, address variableDebtTokenAddress, address interestRateStrategyAddress, uint128 accruedToTreasury, uint128 unbacked, uint128 isolationModeTotalDebt))",
]);

/** Supply APY of the LayerBank WETH market, compounded per second from the on-chain rate. */
async function layerBankApy(client: NonNullable<ReturnType<typeof usePublicClient>>): Promise<number> {
  const reserve = await client.readContract({
    address: LAYERBANK_POOL,
    abi: aavePoolAbi,
    functionName: "getReserveData",
    args: [addresses.weth],
  });
  const apr = Number(reserve.currentLiquidityRate) / RAY;
  return (1 + apr / SECONDS_PER_YEAR) ** SECONDS_PER_YEAR - 1;
}

/** Trailing 7-day APY of the Morpho vault, from the change in its share price. */
// Trailing share-price reads need historical state, which the public
// Robinhood RPC does not serve. dRPC's public endpoint is archive-enabled
// and needs no key; it is used only for this read.
const archiveClient = createPublicClient({
  chain: robinhoodChain,
  transport: http("https://robinhood.drpc.org"),
});

async function morphoApy(_client: NonNullable<ReturnType<typeof usePublicClient>>): Promise<number> {
  const client = archiveClient;
  const unit = 10n ** 27n;
  const latest = await client.getBlock();

  // Estimate the block from about seven days ago using the recent average block time.
  const probeDistance = latest.number > 100_000n ? 100_000n : latest.number;
  const probe = await client.getBlock({ blockNumber: latest.number - probeDistance });
  const secondsPerBlock = Number(latest.timestamp - probe.timestamp) / Number(probeDistance);
  if (!(secondsPerBlock > 0)) throw new Error("cannot estimate block time");
  const back = BigInt(Math.min(Number(latest.number), Math.round(LOOKBACK_SECONDS / secondsPerBlock)));
  const past = await client.getBlock({ blockNumber: latest.number - back });

  const [nowAssets, pastAssets] = await Promise.all([
    client.readContract({ address: MORPHO_VAULT, abi: erc4626Abi, functionName: "convertToAssets", args: [unit], blockNumber: latest.number }),
    client.readContract({ address: MORPHO_VAULT, abi: erc4626Abi, functionName: "convertToAssets", args: [unit], blockNumber: past.number }),
  ]);

  const elapsed = Number(latest.timestamp - past.timestamp);
  if (pastAssets === 0n || elapsed < 24 * 60 * 60) throw new Error("not enough history");
  const growth = Number((nowAssets * 10n ** 18n) / pastAssets) / 1e18;
  return growth ** (SECONDS_PER_YEAR / elapsed) - 1;
}

function sane(value: number | undefined): number | undefined {
  return value !== undefined && Number.isFinite(value) && value >= 0 && value < 10 ? value : undefined;
}

/** Live strategy rates read from Robinhood Chain. Each value is undefined while loading or if the read fails. */
export function useLiveRates() {
  const client = usePublicClient();

  const morpho = useQuery({
    queryKey: ["live-rate", "morpho", MORPHO_VAULT],
    queryFn: () => morphoApy(client!),
    enabled: Boolean(client) && isConfigured,
    staleTime: 5 * 60_000,
    retry: 1,
  });

  const layerBank = useQuery({
    queryKey: ["live-rate", "layerbank", LAYERBANK_POOL],
    queryFn: () => layerBankApy(client!),
    enabled: Boolean(client) && isConfigured,
    staleTime: 5 * 60_000,
    retry: 1,
  });

  return {
    morphoApy: sane(morpho.data),
    morphoLoading: morpho.isLoading,
    layerBankApy: sane(layerBank.data),
    layerBankLoading: layerBank.isLoading,
  };
}
