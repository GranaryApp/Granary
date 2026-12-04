"use client";

import type { Address } from "viem";
import { useAccount, useReadContract, useReadContracts } from "wagmi";

import { sheafBasketAbi, sheafFactoryAbi } from "@/lib/abis";
import { addresses, isConfigured } from "@/lib/config";
import { isListedBasket } from "@/lib/hiddenBaskets";

export interface Constituent {
  token: Address;
  weightBps: number;
  unitAmount: bigint;
}

export interface BasketInfo {
  address: Address;
  name: string;
  symbol: string;
  totalSupply: bigint;
  mintFeeBps: number;
  constituents: Constituent[];
  /** The connected wallet's balance of basket units, when connected. */
  myBalance?: bigint;
}

/** Lists every basket address created by the SheafFactory. */
export function useBasketAddresses() {
  const count = useReadContract({
    address: addresses.sheafFactory,
    abi: sheafFactoryAbi,
    functionName: "basketCount",
    query: { enabled: isConfigured },
  });

  const total = count.data !== undefined ? Number(count.data) : 0;
  const list = useReadContracts({
    contracts: Array.from({ length: total }, (_, index) => ({
      address: addresses.sheafFactory,
      abi: sheafFactoryAbi,
      functionName: "baskets" as const,
      args: [BigInt(index)] as const,
    })),
    query: { enabled: isConfigured && total > 0 },
  });

  const basketAddresses = (list.data ?? [])
    .filter((item) => item.status === "success")
    .map((item) => item.result as Address)
    .filter(isListedBasket);

  return {
    basketAddresses,
    total: basketAddresses.length,
    isLoading: count.isLoading || list.isLoading,
    error: count.error ?? list.error,
    refetch: async () => {
      await Promise.all([count.refetch(), list.refetch()]);
    },
  };
}

/** Reads the full state of one basket, including its constituents. */
export function useBasketInfo(basket: Address) {
  const { address: account } = useAccount();

  const head = useReadContracts({
    contracts: [
      { address: basket, abi: sheafBasketAbi, functionName: "name" },
      { address: basket, abi: sheafBasketAbi, functionName: "symbol" },
      { address: basket, abi: sheafBasketAbi, functionName: "totalSupply" },
      { address: basket, abi: sheafBasketAbi, functionName: "mintFeeBps" },
      { address: basket, abi: sheafBasketAbi, functionName: "constituentCount" },
    ],
    query: { enabled: isConfigured },
  });

  const myBalance = useReadContract({
    address: basket,
    abi: sheafBasketAbi,
    functionName: "balanceOf",
    args: account ? [account] : undefined,
    query: { enabled: isConfigured && Boolean(account) },
  });

  const headValue = <T,>(index: number): T | undefined => {
    const item = head.data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  const constituentCount = headValue<bigint>(4);
  const count = constituentCount !== undefined ? Number(constituentCount) : 0;

  const parts = useReadContracts({
    contracts: Array.from({ length: count }, (_, index) => ({
      address: basket,
      abi: sheafBasketAbi,
      functionName: "constituentAt" as const,
      args: [BigInt(index)] as const,
    })),
    query: { enabled: isConfigured && count > 0 },
  });

  const constituents: Constituent[] = (parts.data ?? [])
    .filter((item) => item.status === "success")
    .map((item) => {
      const [token, weightBps, unitAmount] = item.result as unknown as [Address, number, bigint];
      return { token, weightBps, unitAmount };
    });

  const name = headValue<string>(0);
  const info: BasketInfo | undefined =
    name !== undefined
      ? {
          address: basket,
          name,
          symbol: headValue<string>(1) ?? "",
          totalSupply: headValue<bigint>(2) ?? 0n,
          mintFeeBps: headValue<number>(3) ?? 0,
          constituents,
          myBalance: account ? myBalance.data : undefined,
        }
      : undefined;

  return {
    info,
    isLoading: head.isLoading || parts.isLoading,
    error: head.error ?? parts.error,
    refetch: async () => {
      await Promise.all([head.refetch(), parts.refetch(), myBalance.refetch()]);
    },
  };
}
