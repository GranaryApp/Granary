"use client";

import { useQuery } from "@tanstack/react-query";
import type { Address } from "viem";
import { usePublicClient, useReadContracts } from "wagmi";

import { factoryAbi, sheafFactoryAbi, timelockAbi, yieldReserveAbi } from "@/lib/abis";
import { addresses, externalAddresses, isConfigured } from "@/lib/config";

/** Scheduled acceptOwnership batch (factory + reserve + sheaf factory) in GranaryTimelock. */
export const OWNERSHIP_ACCEPT_OP = "0xba4564d200337f964219e00ad45e86b3acc198922a981e2525a69ddbd3c613e7" as const;

export type OwnerKind = "safe" | "timelock" | "other";

export type StrategyLoss = { total: bigint; events: number; provisional: bigint };

function ownerKind(owner: string | undefined): OwnerKind | undefined {
  if (!owner) return undefined;
  if (owner.toLowerCase() === externalAddresses.protocolSafe.toLowerCase()) return "safe";
  if (owner.toLowerCase() === addresses.timelock.toLowerCase()) return "timelock";
  return "other";
}

/**
 * Live protocol health: who owns the factory, whether the executor has ever acted,
 * whether the bonus reserve holds anything, and the live index mint fee.
 */
export function useProtocolHealth() {
  const client = usePublicClient();

  const reads = useReadContracts({
    contracts: [
      { address: addresses.factory, abi: factoryAbi, functionName: "owner" },
      { address: addresses.factory, abi: factoryAbi, functionName: "pendingOwner" },
      { address: addresses.factory, abi: factoryAbi, functionName: "executor" },
      { address: addresses.yieldReserve, abi: yieldReserveAbi, functionName: "available", args: [addresses.weth] },
      { address: addresses.yieldReserve, abi: yieldReserveAbi, functionName: "available", args: [addresses.usdg] },
      { address: addresses.sheafFactory, abi: sheafFactoryAbi, functionName: "mintFeeBps" },
      { address: addresses.factory, abi: factoryAbi, functionName: "depositsPaused" },
      { address: addresses.timelock, abi: timelockAbi, functionName: "getMinDelay" },
      { address: addresses.timelock, abi: timelockAbi, functionName: "isOperationReady", args: [OWNERSHIP_ACCEPT_OP] },
      { address: addresses.timelock, abi: timelockAbi, functionName: "isOperationDone", args: [OWNERSHIP_ACCEPT_OP] },
      { address: addresses.timelock, abi: timelockAbi, functionName: "getTimestamp", args: [OWNERSHIP_ACCEPT_OP] },
    ],
    query: { enabled: isConfigured, staleTime: 60_000 },
  });

  const value = <T,>(index: number): T | undefined => {
    const item = reads.data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  const owner = value<Address>(0);
  const pendingOwner = value<Address>(1);
  const executor = value<Address>(2);
  const reserveWeth = value<bigint>(3);
  const reserveUsdg = value<bigint>(4);

  const executorActivity = useQuery({
    queryKey: ["executor-activity", executor],
    enabled: Boolean(client && executor),
    staleTime: 60_000,
    retry: 1,
    queryFn: async () => {
      const [nonce, balance] = await Promise.all([
        client!.getTransactionCount({ address: executor! }),
        client!.getBalance({ address: executor! }),
      ]);
      return { nonce, balance };
    },
  });

  const reserveKnown = reserveWeth !== undefined && reserveUsdg !== undefined;

  // Realized losses are event-sourced: Silo._recall books any shortfall via LossRealized.
  // The aggregation runs server-side (/api/losses, cached) so phones make one request
  // instead of scanning millions of blocks over RPC.
  const strategyLosses = useQuery({
    queryKey: ["strategy-losses"],
    enabled: isConfigured,
    staleTime: 300_000,
    retry: 2,
    queryFn: async () => {
      const res = await fetch("/api/losses");
      if (!res.ok) throw new Error("loss scan unavailable");
      const data = (await res.json()) as {
        losses: { strategy: string; total: string; events: number; provisional?: string }[];
        provisionalSupported?: boolean;
        complete?: boolean;
      };
      // A partial scan must never render as "None recorded".
      if (data.complete === false) throw new Error("loss scan incomplete");
      const byStrategy = new Map<string, StrategyLoss>();
      for (const entry of data.losses) {
        byStrategy.set(entry.strategy.toLowerCase(), {
          total: BigInt(entry.total),
          events: entry.events,
          provisional: BigInt(entry.provisional ?? "0"),
        });
      }
      return { byStrategy, provisionalSupported: data.provisionalSupported === true };
    },
  });

  const lossFor = (strategy: Address): StrategyLoss | undefined =>
    strategyLosses.data?.byStrategy.get(strategy.toLowerCase());

  return {
    owner,
    ownerKind: ownerKind(owner),
    pendingOwner,
    pendingIsTimelock: pendingOwner?.toLowerCase() === addresses.timelock.toLowerCase(),
    executor,
    executorTxCount: executorActivity.data?.nonce,
    executorBalance: executorActivity.data?.balance,
    /** false only once we know the executor wallet has never sent a transaction. */
    executorEverActive: executorActivity.data ? executorActivity.data.nonce > 0 : undefined,
    reserveWeth,
    reserveUsdg,
    /** Bonus yield can only be paid when the reserve holds tokens. */
    bonusFunded: reserveKnown ? reserveWeth! > 0n || reserveUsdg! > 0n : undefined,
    mintFeeBps: value<number>(5),
    depositsPaused: value<boolean>(6),
    /** Timelock minimum delay in seconds, read live from GranaryTimelock. */
    timelockMinDelay: value<bigint>(7),
    /** Scheduled ownership-accept batch: ready to execute / already executed / ready-at timestamp. */
    ownershipAcceptReady: value<boolean>(8),
    ownershipAcceptDone: value<boolean>(9),
    ownershipAcceptAt: value<bigint>(10),
    /** Realized losses per strategy from LossRealized events; undefined until the scan finishes. */
    lendingLoss: lossFor(addresses.lendingStrategy),
    layerBankLoss: lossFor(externalAddresses.aaveStrategy),
    liquidityLoss: lossFor(addresses.liquidityStrategy),
    lossesKnown: strategyLosses.data !== undefined,
    /** false while live contracts predate LossProvisional: provisional is n/a, not zero. */
    provisionalSupported: strategyLosses.data?.provisionalSupported ?? false,
    isLoading: reads.isLoading,
    isError: reads.isError,
  };
}
