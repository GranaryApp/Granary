"use client";

import Link from "next/link";
import { useReadContracts } from "wagmi";

import { AddressLink } from "@/components/Common";
import { useProtocolHealth } from "@/hooks/useProtocolHealth";
import { useTimelockQueue } from "@/hooks/useTimelockQueue";
import { factoryAbi, yieldReserveAbi } from "@/lib/abis";
import { addresses, externalAddresses, isConfigured, links } from "@/lib/config";
import { formatAmount, formatBps } from "@/lib/format";
import { PageHeader } from "@/components/PageHeader";
import { InkTick } from "@/components/Sketches";

const PROTOCOL_SAFE = externalAddresses.protocolSafe;

const CONTRACTS = [
  {
    name: "GranaryFactory",
    address: addresses.factory,
    blurb: "Creates Vaults and keeps the asset, strategy, and profile registries. Holds no user funds.",
  },
  {
    name: "YieldReserve",
    address: addresses.yieldReserve,
    blurb: "Holds reward tokens funded in advance. Yield is credited only against tokens already held here.",
  },
  {
    name: "TwapOracle",
    address: addresses.twapOracle,
    blurb: "Time-weighted average price oracle used by the liquidity strategy.",
  },
  {
    name: "LendingStrategy",
    address: addresses.lendingStrategy,
    blurb: "Deploys Vault capital into an ERC-4626 lending vault, within the caps.",
  },
  {
    name: "LiquidityStrategy",
    address: addresses.liquidityStrategy,
    blurb: "Provides Uniswap v3 liquidity with TWAP deviation and slippage guards, within the caps. Not used by the executor today, so no Vault funds are placed here.",
  },
  {
    name: "SheafFactory",
    address: addresses.sheafFactory,
    blurb: "Creates fully backed Stock Token indexes from the allow-list. Mint fee is hard-capped in code.",
  },
  {
    name: "GranaryTimelock",
    address: addresses.timelock,
    blurb: "Timelock for sensitive protocol changes: a 48-hour delay (172,800 seconds) between scheduling and execution. The live owner and any pending transfer are shown in Live settings above.",
  },
  {
    name: "WETH",
    address: addresses.weth,
    blurb: "Wrapped ETH on Robinhood Chain. Native ETH Vaults wrap deposits into WETH.",
  },
  {
    name: "USDG",
    address: addresses.usdg,
    blurb: "Global Dollar, the stablecoin asset for USDG Vaults.",
  },
] as const;

export default function AboutPage() {
  const reads = useReadContracts({
    contracts: [
      { address: addresses.factory, abi: factoryAbi, functionName: "DEPLOY_CAP_BPS" },
      { address: addresses.factory, abi: factoryAbi, functionName: "executor" },
      { address: addresses.factory, abi: factoryAbi, functionName: "guardian" },
      { address: addresses.factory, abi: factoryAbi, functionName: "depositsPaused" },
      { address: addresses.yieldReserve, abi: yieldReserveAbi, functionName: "available", args: [addresses.weth] },
      { address: addresses.yieldReserve, abi: yieldReserveAbi, functionName: "available", args: [addresses.usdg] },
      { address: addresses.factory, abi: factoryAbi, functionName: "owner" },
    ],
    query: { enabled: isConfigured },
  });

  const value = <T,>(index: number): T | undefined => {
    const item = reads.data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  const deployCapBps = value<number>(0);
  const executor = value<string>(1);
  const guardian = value<string>(2);
  const depositsPaused = value<boolean>(3);
  const availableWeth = value<bigint>(4);
  const availableUsdg = value<bigint>(5);
  const factoryOwner = value<string>(6);
  const health = useProtocolHealth();
  const queue = useTimelockQueue();
  const ownerLabel =
    factoryOwner === undefined
      ? undefined
      : factoryOwner.toLowerCase() === PROTOCOL_SAFE
        ? "Protocol Safe"
        : factoryOwner.toLowerCase() === addresses.timelock.toLowerCase()
          ? "GranaryTimelock"
          : undefined;

  return (
    <div className="mx-auto max-w-3xl">
      <PageHeader section="Learn" title="About Granary" mark="sun">
        Granary is a non-custodial yield and stock-index protocol on Robinhood Chain. Each depositor controls an
        isolated Vault with their own wallet. A protocol executor may place a capped share of Vault capital into
        approved strategies. Users can also bundle allow-listed Robinhood Stock Tokens into fully backed Indexes,
        and unbundle them in kind at any time.
      </PageHeader>

      <h2 className="mt-10 font-display text-2xl font-semibold">What the contracts guarantee</h2>
      <p className="mt-1 text-sm text-muted">Rules written into the code. Nobody, including the team, can switch them off.</p>
      <ol className="mt-5 grid gap-x-8 gap-y-5 sm:grid-cols-2">
        {[
          "Only the depositor can deposit, withdraw or claim. Recalls always return funds to the Vault.",
          "Withdrawals, recalls, and yield claims can never be paused. The guardian can only pause new deposits and deployments.",
          "At most 20% of your principal can ever be deployed, across all strategies combined. That cap is a compile-time constant in the factory code: nobody, including the team and the timelock, can raise it. Profiles only change how that 20% may be spread across strategies, never the total.",
          "Yield is credited only against reward tokens already funded into the reserve. Yield is never created from nothing.",
          "Indexes are fully backed and redeemable in kind. Prices never decide how many units you receive.",
          `The index mint fee is hard-capped at 0.50% in code${
            health.mintFeeBps !== undefined ? ` and is currently ${formatBps(health.mintFeeBps)}` : ""
          }. Unbundling is free.`,
        ].map((text) => (
          <li key={text.slice(0, 24)} className="flex gap-3 text-sm leading-relaxed">
            <InkTick className="mt-0.5 h-5 w-5 shrink-0 text-sage-600 dark:text-sage" />
            <span className="text-muted">{text}</span>
          </li>
        ))}
      </ol>

      <div className="mt-12 flex flex-wrap items-end justify-between gap-2">
        <h2 className="font-display text-2xl font-semibold">Live settings</h2>
        <p className="flex items-center gap-2 text-sm text-muted">
          <span aria-hidden="true" className="h-2 w-2 rounded-full bg-sage" />
          Read from Robinhood Chain just now
        </p>
      </div>
      <p className="mt-1 text-sm text-muted">
        These are the current answers, read live. You do not need to verify them yourself: if a value changes, it
        changes here first.
      </p>
      <dl className="card mt-3 divide-y divide-line px-5 text-sm [&>div]:py-3">
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Deployment cap</dt>
          <dd className="font-mono">{deployCapBps !== undefined ? formatBps(deployCapBps) : "…"}</dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Deposits paused</dt>
          <dd className="font-mono">{depositsPaused === undefined ? "…" : depositsPaused ? "Yes" : "No"}</dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Factory owner</dt>
          <dd>
            {factoryOwner ? (
              <>
                {ownerLabel && <span className="mr-2 text-muted">{ownerLabel}</span>}
                <AddressLink address={factoryOwner} />
              </>
            ) : (
              "…"
            )}
          </dd>
        </div>
        {health.pendingOwner && health.pendingOwner !== "0x0000000000000000000000000000000000000000" && (
          <div className="flex justify-between gap-4">
            <dt className="shrink-0 text-muted">Pending owner</dt>
            <dd className="min-w-0 text-right">
              {health.pendingIsTimelock && <span className="block text-xs text-muted">GranaryTimelock · accept queued</span>}
              <AddressLink address={health.pendingOwner} />
            </dd>
          </div>
        )}
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Admin changes</dt>
          <dd className="font-mono">
            {health.ownerKind === "timelock" ? "48-hour delay" : health.ownerKind === "safe" ? "Immediate (Safe)" : "…"}
          </dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Timelock delay (live)</dt>
          <dd className="font-mono">
            {health.timelockMinDelay !== undefined ? `${Number(health.timelockMinDelay) / 3600} hours` : "…"}
          </dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Ownership transfer to timelock</dt>
          <dd className="font-mono">
            {health.ownershipAcceptDone
              ? "Executed"
              : health.ownershipAcceptReady
                ? "Ready to execute"
                : health.ownershipAcceptAt !== undefined && health.ownershipAcceptAt > 0n
                  ? `Queued, ready ${new Date(Number(health.ownershipAcceptAt) * 1000).toUTCString().replace("GMT", "UTC")}`
                  : "…"}
          </dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Executor</dt>
          <dd>
            {health.executorTxCount !== undefined && (
              <span className="mr-2 text-muted">
                {health.executorTxCount === 0 ? "not started yet" : `${health.executorTxCount} txs sent`}
              </span>
            )}
            {executor ? <AddressLink address={executor} /> : "…"}
          </dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Guardian</dt>
          <dd>{guardian ? <AddressLink address={guardian} /> : "…"}</dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Reserve available (ETH)</dt>
          <dd className="font-mono">{availableWeth !== undefined ? formatAmount(availableWeth, 18) : "…"}</dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Reserve available (USDG)</dt>
          <dd className="font-mono">{availableUsdg !== undefined ? formatAmount(availableUsdg, 6) : "…"}</dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Realized losses: Lending (USDG)</dt>
          <dd className="font-mono">
            {!health.lossesKnown
              ? "…"
              : health.lendingLoss
                ? `${formatAmount(health.lendingLoss.total, 6)} USDG (${health.lendingLoss.events} event${health.lendingLoss.events === 1 ? "" : "s"}${health.provisionalSupported && health.lendingLoss.provisional > 0n ? `, of which ${formatAmount(health.lendingLoss.provisional, 6)} USDG provisional` : ""})`
                : "None recorded"}
          </dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Realized losses: WETH lending via LayerBank (Aave V3 fork)</dt>
          <dd className="font-mono">
            {!health.lossesKnown
              ? "…"
              : health.layerBankLoss
                ? `${formatAmount(health.layerBankLoss.total, 18)} ETH (${health.layerBankLoss.events} event${health.layerBankLoss.events === 1 ? "" : "s"}${health.provisionalSupported && health.layerBankLoss.provisional > 0n ? `, of which ${formatAmount(health.layerBankLoss.provisional, 18)} ETH provisional` : ""})`
                : "None recorded"}
          </dd>
        </div>
        <div className="flex flex-wrap justify-between gap-2">
          <dt className="text-muted">Realized losses: Liquidity (not used by executor)</dt>
          <dd className="font-mono">
            {!health.lossesKnown
              ? "…"
              : health.liquidityLoss
                ? `${health.liquidityLoss.events} event${health.liquidityLoss.events === 1 ? "" : "s"}${health.provisionalSupported && health.liquidityLoss.provisional > 0n ? " (includes provisional losses)" : ""}`
                : "None recorded"}
          </dd>
        </div>
      </dl>
      <p className="mt-2 text-xs text-muted">
        Realized losses are summed live from LossRealized events emitted by Vaults since the factory deployment. A
        loss is booked only when a strategy returns less than the settled amount on recall.{" "}
        {health.provisionalSupported
          ? "A loss marked provisional was booked while the strategy still held value for the Vault; that value can return as earnings on a later recall. Provisional amounts are part of the realized total, not subtracted from it."
          : "Provisional loss labeling is n/a in this version: the current contracts do not emit it, so no provisional figure is shown rather than a misleading zero."}
      </p>
      <p className="mt-2 text-xs text-muted">
        Verify independently: the same values are exposed as machine-readable JSON at{" "}
        <a className="underline" href="/api/protocol">/api/protocol</a>,{" "}
        <a className="underline" href="/api/timelock-queue">/api/timelock-queue</a> and{" "}
        <a className="underline" href="/api/losses">/api/losses</a>, or read the contracts directly with the view
        functions listed in Docs (owner(), DEPLOY_CAP_BPS(), getMinDelay(), balanceOf(address)).
      </p>

      <h2 id="timelock-queue" className="mt-12 font-display text-2xl font-semibold">Timelock queue</h2>
      <p className="mt-1 text-sm text-muted">
        Every admin change waits in the GranaryTimelock for 48 hours before it can execute. These are the
        operations currently waiting, read live from chain events. Nothing here has taken effect yet.
      </p>
      {!queue.known ? (
        <p className="card mt-4 px-5 py-4 text-sm text-muted">Reading the queue…</p>
      ) : queue.ops && queue.ops.length > 0 ? (
        <ul className="card mt-4 divide-y divide-line">
          {queue.ops.map((op) => {
            const grouped = new Map<string, number>();
            for (const call of op.calls) grouped.set(call.fn, (grouped.get(call.fn) ?? 0) + 1);
            const readyDate = new Date(Number(BigInt(op.readyAt)) * 1000);
            return (
              <li key={op.id} className="px-5 py-4">
                <div className="flex flex-wrap items-baseline justify-between gap-2">
                  <p className="font-display font-semibold">
                    {op.calls.length} call{op.calls.length === 1 ? "" : "s"} queued
                  </p>
                  <p className="text-sm text-muted">
                    {op.ready ? "Ready to execute" : "Waiting"} · ready{" "}
                    {readyDate.toUTCString().replace("GMT", "UTC")}
                  </p>
                </div>
                <ul className="mt-2 space-y-1 text-sm text-muted">
                  {[...grouped.entries()].map(([fn, count]) => (
                    <li key={fn} className="font-mono text-xs">
                      {fn}
                      {count > 1 ? ` ×${count}` : ""}
                    </li>
                  ))}
                </ul>
                <p className="mt-2 break-all font-mono text-xs text-muted">Operation {op.id}</p>
              </li>
            );
          })}
        </ul>
      ) : (
        <p className="card mt-4 px-5 py-4 text-sm text-muted">
          The queue is empty. No admin change is waiting to execute.
        </p>
      )}

      <h2 id="contracts" className="mt-12 font-display text-2xl font-semibold">Contracts</h2>
      <p className="mt-1 text-sm text-muted">
        Every Granary contract is verified on Sourcify with an exact match. The full list, including the Vault
        implementation and the LayerBank strategy, is in the{" "}
        <Link href="/docs#contracts" className="underline underline-offset-4">
          Docs
        </Link>
        .
      </p>
      <ul className="card mt-4 divide-y divide-line">
        {CONTRACTS.map((contract) => (
          <li key={contract.name} className="flex flex-wrap items-baseline justify-between gap-2 px-5 py-4">
            <div>
              <p className="font-display font-semibold">{contract.name}</p>
              <p className="text-sm text-muted">{contract.blurb}</p>
            </div>
            <AddressLink address={contract.address} />
          </li>
        ))}
      </ul>

      <h2 className="mt-12 font-display text-2xl font-semibold">Contact</h2>
      <p className="mt-1 text-sm text-muted">Found a bug or a security issue? Write to us directly.</p>
      <ul className="mt-4 flex flex-wrap gap-3 text-sm">
        {links.contactEmail && (
          <li>
            <a href={`mailto:${links.contactEmail}`} className="btn-secondary">
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden="true">
                <rect x="3" y="5" width="18" height="14" rx="2" stroke="currentColor" strokeWidth="1.6" />
                <path d="M4 7l8 6 8-6" stroke="currentColor" strokeWidth="1.6" strokeLinejoin="round" />
              </svg>
              {links.contactEmail}
            </a>
          </li>
        )}
        {links.github && (
          <li>
            GitHub:{" "}
            <a href={links.github} target="_blank" rel="noopener noreferrer" className="font-medium underline">
              {links.github}
            </a>
          </li>
        )}
        {links.x && (
          <li>
            X:{" "}
            <a href={links.x} target="_blank" rel="noopener noreferrer" className="font-medium underline">
              {links.x}
            </a>
          </li>
        )}
      </ul>
    </div>
  );
}
