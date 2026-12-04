"use client";

import { useAccount, useSwitchChain } from "wagmi";

import { isConfigured, missingConfig, robinhoodChain } from "@/lib/config";

export function RiskNotice({ className = "" }: { className?: string }) {
  return (
    <p className={`rounded-xl border border-wheat/60 bg-wheat/15 px-4 py-3 text-sm ${className}`} role="note">
      Yield is variable and is not guaranteed, and strategy
      deployments carry market and smart-contract risk.
    </p>
  );
}

/** Warns when the wallet is connected to a different network and offers a one-click switch. */
export function NetworkGuard() {
  const { isConnected, chainId } = useAccount();
  const { switchChain, isPending } = useSwitchChain();

  if (!isConnected || chainId === robinhoodChain.id) return null;

  return (
    <div className="border-b border-barn/40 bg-barn/10" role="alert">
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-3 px-4 py-2.5 text-sm">
        <span>Your wallet is on another network. Granary runs on {robinhoodChain.name}.</span>
        <button
          type="button"
          className="btn-primary py-1.5"
          disabled={isPending}
          onClick={() => switchChain({ chainId: robinhoodChain.id })}
        >
          {isPending ? "Switching…" : `Switch to ${robinhoodChain.name}`}
        </button>
      </div>
    </div>
  );
}

/** Shown to operators when required environment variables are missing. */
export function ConfigNotice() {
  if (isConfigured) return null;
  return (
    <div className="border-b border-barn/40 bg-barn/10" role="alert">
      <p className="mx-auto max-w-6xl px-4 py-2.5 text-sm">
        Granary is temporarily unavailable due to a configuration error. Please try again later.
      </p>
    </div>
  );
}
