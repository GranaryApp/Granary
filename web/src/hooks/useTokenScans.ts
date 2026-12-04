"use client";

import { useEffect, useState } from "react";
import type { Address } from "viem";

export interface TokenScan {
  address: string;
  name?: string;
  symbol?: string;
  isHoneypot?: string;
  buyTax?: string;
  sellTax?: string;
  isMintable?: string;
  isProxy?: string;
  canTakeBackOwnership?: string;
  ownerChangeBalance?: string;
  hiddenOwner?: string;
  selfdestruct?: string;
  transferPausable?: string;
  cannotBuy?: string;
  cannotSellAll?: string;
  isOpenSource?: string;
  holderCount?: string;
}

/** Fetches GoPlus token scans for the given tokens via the /api/scan proxy. */
export function useTokenScans(tokens: Address[]) {
  const key = tokens.map((t) => t.toLowerCase()).sort().join(",");
  const [scans, setScans] = useState<Record<string, TokenScan>>({});
  const [isLoading, setIsLoading] = useState(false);

  useEffect(() => {
    if (!key) {
      setScans({});
      return;
    }
    let cancelled = false;
    setIsLoading(true);
    fetch(`/api/scan?tokens=${encodeURIComponent(key)}`)
      .then((res) => (res.ok ? res.json() : Promise.reject(new Error("scan failed"))))
      .then((body: { scans?: Record<string, TokenScan> }) => {
        if (!cancelled) setScans(body.scans ?? {});
      })
      .catch(() => {
        if (!cancelled) setScans({});
      })
      .finally(() => {
        if (!cancelled) setIsLoading(false);
      });
    return () => {
      cancelled = true;
    };
  }, [key]);

  return { scans, isLoading };
}
