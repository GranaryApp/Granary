"use client";

import Link from "next/link";

import { useProtocolHealth } from "@/hooks/useProtocolHealth";
import { DEPLOY_CAP_BPS } from "@/lib/config";
import { formatBps } from "@/lib/format";

/**
 * Live protocol status, presented as answers rather than homework: who owns
 * the factory, how admin changes work, whether deposits are open, and the
 * deployment cap, all read from Robinhood Chain when the page loads.
 */
export function ProtocolStatusStrip() {
  const health = useProtocolHealth();

  const owner =
    health.ownerKind === "timelock"
      ? "GranaryTimelock"
      : health.ownerKind === "safe"
        ? "Protocol Safe (2-of-3)"
        : health.ownerKind === "other"
          ? "Custom owner"
          : "…";
  const adminChanges =
    health.ownerKind === "timelock"
      ? health.timelockMinDelay !== undefined
        ? `${Number(health.timelockMinDelay) / 3600}-hour delay`
        : "Timelock delay"
      : health.ownerKind === "safe"
        ? "Immediate (Safe)"
        : "…";
  const deposits = health.depositsPaused === undefined ? "…" : health.depositsPaused ? "Paused" : "Open";

  const items: [string, string][] = [
    ["Factory owner", owner],
    ["Admin changes", adminChanges],
    ["Deposits", deposits],
    ["Deployment cap", formatBps(DEPLOY_CAP_BPS)],
  ];

  return (
    <div className="card mt-6 px-5 py-4">
      <p className="flex items-center gap-2 text-sm font-medium">
        <span aria-hidden="true" className="h-2 w-2 rounded-full bg-sage" />
        Protocol status, read live from Robinhood Chain
      </p>
      <dl className="mt-3 grid grid-cols-2 gap-x-4 gap-y-2 text-sm sm:grid-cols-4">
        {items.map(([label, value]) => (
          <div key={label}>
            <dt className="text-xs text-muted">{label}</dt>
            <dd className="mt-0.5 font-mono text-sm font-semibold">{value}</dd>
          </div>
        ))}
      </dl>
      <p className="mt-3 text-xs text-muted">
        These are the current answers, not a checklist for you. If any value changes, it changes here first. Full
        detail on the{" "}
        <Link href="/about" className="underline underline-offset-4">
          About page
        </Link>
        .
      </p>
    </div>
  );
}
