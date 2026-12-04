"use client";

import { useReadContracts } from "wagmi";

import type { Address } from "viem";

import { factoryAbi } from "@/lib/abis";
import { addresses, isConfigured, PROFILES } from "@/lib/config";
import { formatBps, formatPct } from "@/lib/format";
import { effectiveApy, lendingStrategyFor } from "@/lib/yield";

/** Six ascending bars; filled count and color rise with the profile's risk posture. */
function RiskBars({ profileId }: { profileId: number }) {
  const filled = profileId + 1;
  const fillColor = profileId <= 1 ? "bg-sage" : profileId <= 3 ? "bg-wheat" : "bg-barn";
  return (
    <span
      className="flex shrink-0 items-end gap-[3px]"
      role="img"
      aria-label={`Risk level ${filled} of 6`}
      title={`Risk level ${filled} of 6`}
    >
      {Array.from({ length: 6 }, (_, index) => (
        <span
          key={index}
          aria-hidden="true"
          className={`w-[5px] rounded-sm ${index < filled ? fillColor : "bg-line"}`}
          style={{ height: `${6 + index * 2}px` }}
        />
      ))}
    </span>
  );
}

function strategyText(approved: boolean | undefined, weightBps: number | undefined): string {
  if (approved === undefined) return "…";
  return approved ? `Approved · max ${formatBps(weightBps ?? 0)}` : "Not approved";
}

/**
 * One selectable risk-profile card with live on-chain details for the chosen asset:
 * the strategy that asset uses, its max weight for this profile, and the realistic
 * APY on the whole Vault (strategy APY x the share that can be deployed).
 */
export function ProfileCard({
  profileId,
  selected,
  onSelect,
  deployCapBps,
  asset,
  strategyApyValue,
}: {
  profileId: number;
  selected: boolean;
  onSelect: () => void;
  deployCapBps: number | undefined;
  asset: Address;
  strategyApyValue: number | undefined;
}) {
  const profile = PROFILES[profileId];
  const strategy = lendingStrategyFor(asset);

  const reads = useReadContracts({
    contracts: [
      {
        address: addresses.factory,
        abi: factoryAbi,
        functionName: "isStrategyApprovedForProfile",
        args: [profileId, strategy.address],
      },
      {
        address: addresses.factory,
        abi: factoryAbi,
        functionName: "strategyMaxWeightBps",
        args: [profileId, strategy.address],
      },
    ],
    query: { enabled: isConfigured },
  });

  const readValue = <T,>(index: number): T | undefined => {
    const item = reads.data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  const approved = readValue<boolean>(0);
  const weight = readValue<number>(1);
  const realistic = approved && weight !== undefined ? effectiveApy(strategyApyValue, weight, deployCapBps ?? 2000) : approved === false ? 0 : undefined;

  return (
    <button
      type="button"
      aria-pressed={selected}
      onClick={onSelect}
      className={`w-full rounded-xl border px-4 py-3.5 text-left transition ${
        selected ? "border-wheat bg-wheat/20" : "border-line hover:border-wheat"
      }`}
    >
      <span className="flex items-start justify-between gap-3">
        <span className="min-w-0">
          <span className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
            <span className="font-display text-lg font-semibold">{profile.name}</span>
            <span className="whitespace-nowrap font-mono text-xs text-muted">Profile {profileId}</span>
            {selected && <span className="chip border-wheat bg-wheat/30">Selected</span>}
          </span>
        </span>
        <span className="flex shrink-0 items-center gap-3">
          <span className="text-right">
            <span className="block whitespace-nowrap font-mono text-base font-semibold">{realistic !== undefined ? formatPct(realistic) : "…"}</span>
            <span className="block whitespace-nowrap text-[11px] text-muted">est. APY</span>
          </span>
          <RiskBars profileId={profileId} />
        </span>
      </span>
      <span className="mt-1 block text-sm text-muted">{profile.description}</span>
      <span className="mt-3 block space-y-1 text-sm">
        <span className="flex justify-between gap-4">
          <span className="min-w-0 text-muted">{strategy.name}</span>
          <span className="shrink-0 whitespace-nowrap text-right font-mono">{strategyText(approved, weight)}</span>
        </span>
        <span className="flex justify-between gap-4">
          <span className="text-muted">Vault deploy cap</span>
          <span className="font-mono">{deployCapBps !== undefined ? formatBps(deployCapBps) : "…"}</span>
        </span>
      </span>
    </button>
  );
}
