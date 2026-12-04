"use client";

import { useProtocolHealth } from "@/hooks/useProtocolHealth";

/**
 * Drop-in notes for the Home page, so a customised page.tsx can keep its own
 * design and still show the two facts that must stay accurate:
 *
 *   import { OwnershipNote, RealisticYieldNote } from "@/components/HomeNotes";
 *   <RealisticYieldNote />   // under the integrations / strategy-rate cards
 *   <OwnershipNote />        // under the contracts table
 */

/** Strategy rates vs what a Vault actually earns (only the deployed share). */
export function RealisticYieldNote({ className = "mt-3" }: { className?: string }) {
  return (
    <p className={`${className} text-xs text-muted`}>
      Strategy rates are what the underlying market pays. A Vault earns that rate only on the share it deploys: up to
      20% of principal under one protocol-wide hard cap (Saver caps at 10% deployed in total, Steady at 16%;
      profiles set per-strategy concentration limits, never the total), so a realistic Vault APY is at most about
      one fifth of the rates above. The rest stays idle and always withdrawable.
    </p>
  );
}

/** Who can change protocol settings right now, read live from the factory. */
export function OwnershipNote({ className = "mt-3" }: { className?: string }) {
  const health = useProtocolHealth();

  let status = "Check the live owner on the About page before you rely on any setting.";
  if (health.ownerKind === "timelock") {
    status = "The factory is owned by GranaryTimelock, so every admin change waits 48 hours.";
  } else if (health.ownerKind === "safe") {
    status = `Right now the Protocol Safe owns the factory and its changes apply immediately${
      health.pendingIsTimelock ? "; ownership is queued to move to GranaryTimelock (48-hour delay on every change)" : ""
    }.`;
  }

  return (
    <p className={`${className} text-xs text-muted`}>
      Strategy approvals, the executor and the yield reserve are set by the factory owner. {status}
    </p>
  );
}
