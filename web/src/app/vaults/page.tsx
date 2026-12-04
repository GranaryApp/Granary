"use client";

import Link from "next/link";
import type { Address } from "viem";
import { useAccount, useReadContracts } from "wagmi";

import { StatTile } from "@/components/Common";
import { SiloCard } from "@/components/SiloCard";
import { useProtocolHealth } from "@/hooks/useProtocolHealth";
import { useMySiloAddresses } from "@/hooks/useSilos";
import { siloAbi } from "@/lib/abis";
import { addresses, isConfigured, robinhoodChain } from "@/lib/config";
import { formatAmount } from "@/lib/format";
import { ConnectPrompt } from "@/components/ConnectPrompt";
import { PageHeader } from "@/components/PageHeader";

/** Totals across every Vault the wallet owns, per asset. */
function useTotals(silos: Address[]) {
  const reads = useReadContracts({
    contracts: silos.flatMap((silo) => [
      { address: silo, abi: siloAbi, functionName: "asset" as const },
      { address: silo, abi: siloAbi, functionName: "principal" as const },
      { address: silo, abi: siloAbi, functionName: "deployed" as const },
    ]),
    query: { enabled: isConfigured && silos.length > 0 },
  });
  const totals = { eth: { principal: 0n, deployed: 0n }, usdg: { principal: 0n, deployed: 0n } };
  silos.forEach((_, i) => {
    const asset = reads.data?.[i * 3];
    const principal = reads.data?.[i * 3 + 1];
    const deployed = reads.data?.[i * 3 + 2];
    if (asset?.status !== "success") return;
    const bucket = (asset.result as string).toLowerCase() === addresses.weth.toLowerCase() ? totals.eth : totals.usdg;
    bucket.principal += principal?.status === "success" ? (principal.result as bigint) : 0n;
    bucket.deployed += deployed?.status === "success" ? (deployed.result as bigint) : 0n;
  });
  return { totals, isLoading: reads.isLoading };
}

export default function VaultsPage() {
  const { isConnected, chainId } = useAccount();
  const silos = useMySiloAddresses();
  const health = useProtocolHealth();
  const list = (silos.data ?? []) as Address[];
  const { totals, isLoading: totalsLoading } = useTotals(list);
  const wrongChain = isConnected && chainId !== robinhoodChain.id;

  return (
    <div>
      <PageHeader
        section="Vaults"
        title="My Vaults"
        mark="silos"
        actions={
          <Link href="/create" className="btn-primary">
            New Vault
          </Link>
        }
      >
        Every Vault your wallet controls. Only you can deposit, withdraw, and claim.
      </PageHeader>

      {!isConnected ? (
        <ConnectPrompt body="Your Vaults are read straight from Robinhood Chain for the connected wallet: balances, what is earning, and what you can withdraw right now." />
      ) : wrongChain ? (
        <div className="card mt-6 p-6 text-center text-sm">
          Switch your wallet to {robinhoodChain.name} (use the banner above) to see and manage your Vaults.
        </div>
      ) : silos.isLoading ? (
        <div className="mt-6 space-y-4" aria-busy="true">
          {[0, 1].map((i) => (
            <div key={i} className="card h-48 animate-pulse" />
          ))}
        </div>
      ) : silos.error ? (
        <div className="mt-6 rounded-xl border border-barn/50 bg-barn/10 px-4 py-3 text-sm" role="alert">
          Could not load your Vaults. The network may be busy.{" "}
          <button type="button" className="font-medium underline" onClick={() => void silos.refetch()}>
            Try again
          </button>
        </div>
      ) : list.length === 0 ? (
        <div className="card mt-6 p-8 text-center">
          <p className="font-display text-xl font-semibold">No Vaults yet</p>
          <p className="mt-1 text-sm text-muted">Open one in a single transaction, then deposit ETH or USDG.</p>
          <Link href="/create" className="btn-primary mt-5 inline-flex">
            Create your first Vault
          </Link>
        </div>
      ) : (
        <>
          <section aria-label="Your totals" className="mt-6 grid grid-cols-2 gap-3 lg:grid-cols-4">
            <StatTile label="Vaults" value={list.length.toString()} />
            <StatTile
              label="ETH in Vaults"
              value={totalsLoading ? "…" : `${formatAmount(totals.eth.principal, 18)} ETH`}
              hint={totals.eth.principal > 0n ? `${formatAmount(totals.eth.deployed, 18)} ETH deployed` : undefined}
            />
            <StatTile
              label="USDG in Vaults"
              value={totalsLoading ? "…" : `${formatAmount(totals.usdg.principal, 6)} USDG`}
              hint={totals.usdg.principal > 0n ? `${formatAmount(totals.usdg.deployed, 6)} USDG deployed` : undefined}
            />
            <StatTile
              label="Executor"
              value={health.executorEverActive === undefined ? "…" : health.executorEverActive ? "Active" : "Not started"}
              hint={
                health.executorTxCount !== undefined
                  ? `${health.executorTxCount} transactions sent`
                  : "Deploys idle funds into strategies"
              }
            />
          </section>

          {health.executorEverActive === false && (
            <p className="mt-4 rounded-xl border border-wheat/60 bg-wheat/15 px-4 py-3 text-sm" role="status">
              The protocol executor has not deployed any funds yet, so Vaults are currently idle and earn 0%. Deposits
              and withdrawals work normally, and your funds stay fully withdrawable.
            </p>
          )}
          {health.depositsPaused && (
            <p className="mt-4 rounded-xl border border-barn/50 bg-barn/10 px-4 py-3 text-sm" role="alert">
              New deposits are paused by the guardian. Withdrawals, recalls and claims keep working.
            </p>
          )}

          <div className="mt-6 space-y-5">
            {list.map((silo) => (
              <SiloCard
                key={silo}
                silo={silo}
                executorEverActive={health.executorEverActive}
                bonusFunded={health.bonusFunded}
                depositsPaused={health.depositsPaused}
              />
            ))}
          </div>
        </>
      )}
    </div>
  );
}
