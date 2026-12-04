"use client";

import type { Address } from "viem";
import { useAccount, useReadContract, useReadContracts } from "wagmi";

import { factoryAbi, siloAbi, strategyAbi } from "@/lib/abis";
import { addresses, isConfigured } from "@/lib/config";

export interface SiloInfo {
  address: Address;
  asset: Address;
  profileId: number;
  deployCapBps: number;
  minDeposit: bigint;
  principal: bigint;
  deployed: bigint;
  free: bigint;
  creditedYield: bigint;
  claimSchedule: number;
  lastClaimAt: bigint;
  strategiesUsedCount: bigint;
  maxDeployable: bigint;
}

/** Lists the connected wallet's Silo addresses from the factory. */
export function useMySiloAddresses() {
  const { address } = useAccount();
  return useReadContract({
    address: addresses.factory,
    abi: factoryAbi,
    functionName: "silosOf",
    args: address ? [address] : undefined,
    query: { enabled: Boolean(address) && isConfigured },
  });
}

/** Reads the full state of one Silo. */
export function useSiloInfo(silo: Address) {
  const { data, ...rest } = useReadContracts({
    contracts: [
      { address: silo, abi: siloAbi, functionName: "asset" },
      { address: silo, abi: siloAbi, functionName: "profileId" },
      { address: silo, abi: siloAbi, functionName: "deployCapBps" },
      { address: silo, abi: siloAbi, functionName: "minDeposit" },
      { address: silo, abi: siloAbi, functionName: "principal" },
      { address: silo, abi: siloAbi, functionName: "deployed" },
      { address: silo, abi: siloAbi, functionName: "free" },
      { address: silo, abi: siloAbi, functionName: "creditedYield" },
      { address: silo, abi: siloAbi, functionName: "claimSchedule" },
      { address: silo, abi: siloAbi, functionName: "lastClaimAt" },
      { address: silo, abi: siloAbi, functionName: "strategiesUsedCount" },
      { address: silo, abi: siloAbi, functionName: "maxDeployable" },
    ],
    query: { enabled: isConfigured },
  });

  const value = <T,>(index: number): T | undefined => {
    const item = data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  const asset = value<Address>(0);
  const info: SiloInfo | undefined =
    asset !== undefined
      ? {
          address: silo,
          asset,
          profileId: value<number>(1) ?? 0,
          deployCapBps: value<number>(2) ?? 0,
          minDeposit: value<bigint>(3) ?? 0n,
          principal: value<bigint>(4) ?? 0n,
          deployed: value<bigint>(5) ?? 0n,
          free: value<bigint>(6) ?? 0n,
          creditedYield: value<bigint>(7) ?? 0n,
          claimSchedule: value<number>(8) ?? 0,
          lastClaimAt: value<bigint>(9) ?? 0n,
          strategiesUsedCount: value<bigint>(10) ?? 0n,
          maxDeployable: value<bigint>(11) ?? 0n,
        }
      : undefined;

  return { info, ...rest };
}

/** Protocol-wide stats for the home page. */
export function useProtocolStats() {
  const { data, ...rest } = useReadContracts({
    contracts: [
      { address: addresses.factory, abi: factoryAbi, functionName: "totalSilos" },
      { address: addresses.factory, abi: factoryAbi, functionName: "totalPrincipal", args: [addresses.weth] },
      { address: addresses.factory, abi: factoryAbi, functionName: "totalPrincipal", args: [addresses.usdg] },
      { address: addresses.factory, abi: factoryAbi, functionName: "depositsPaused" },
      { address: addresses.factory, abi: factoryAbi, functionName: "DEPLOY_CAP_BPS" },
    ],
    query: { enabled: isConfigured },
  });

  const value = <T,>(index: number): T | undefined => {
    const item = data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  return {
    totalSilos: value<bigint>(0),
    totalPrincipalWeth: value<bigint>(1),
    totalPrincipalUsdg: value<bigint>(2),
    depositsPaused: value<boolean>(3),
    deployCapBps: value<number>(4),
    ...rest,
  };
}

export interface StrategyPosition {
  strategy: Address;
  /** Principal the Vault has recorded as deployed here. */
  deployed: bigint;
  /** What the strategy says the position is worth now. */
  value: bigint;
}

/** Per-strategy positions of one Silo, with the live value of each. */
export function useSiloPositions(silo: Address, count: number) {
  const list = useReadContracts({
    contracts: Array.from({ length: count }, (_, index) => ({
      address: silo,
      abi: siloAbi,
      functionName: "strategiesUsed" as const,
      args: [BigInt(index)] as const,
    })),
    query: { enabled: isConfigured && count > 0 },
  });
  const strategies = (list.data ?? [])
    .filter((item) => item.status === "success")
    .map((item) => item.result as Address);

  const details = useReadContracts({
    contracts: strategies.flatMap((strategy) => [
      { address: silo, abi: siloAbi, functionName: "deployedPerStrategy" as const, args: [strategy] as const },
      { address: strategy, abi: strategyAbi, functionName: "balanceOf" as const, args: [silo] as const },
    ]),
    query: { enabled: isConfigured && strategies.length > 0 },
  });

  const positions: StrategyPosition[] = strategies.map((strategy, index) => {
    const deployed = details.data?.[index * 2];
    const value = details.data?.[index * 2 + 1];
    return {
      strategy,
      deployed: deployed?.status === "success" ? (deployed.result as bigint) : 0n,
      value: value?.status === "success" ? (value.result as bigint) : 0n,
    };
  });

  const unrealised = positions.reduce((sum, p) => sum + (p.value > p.deployed ? p.value - p.deployed : 0n), 0n);

  return {
    positions,
    unrealised,
    refetch: async () => {
      await Promise.all([list.refetch(), details.refetch()]);
    },
  };
}
