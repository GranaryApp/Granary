"use client";

import { useEffect, useState, type ReactNode } from "react";
import { formatUnits, type Abi, type Address } from "viem";
import { useAccount, useBalance, usePublicClient, useReadContract, useWriteContract } from "wagmi";

import { AddressLink, TxStatus, type TxState } from "@/components/Common";
import { useLiveRates } from "@/hooks/useLiveRates";
import { useSiloInfo, useSiloPositions } from "@/hooks/useSilos";
import { erc20Abi, factoryAbi, siloAbi } from "@/lib/abis";
import { addresses, assetByAddress, profileLabel } from "@/lib/config";
import { errorMessage, formatAmount, formatBps, formatPct, parseAmountInput } from "@/lib/format";
import {
  currentVaultApy,
  effectiveApy,
  lendingStrategyFor,
  maxWithdrawable,
  minProfitableDeploy,
  plannedDeploy,
  strategyApy,
} from "@/lib/yield";

const SCHEDULES = ["Manual", "Weekly", "Monthly"] as const;
/** ETH kept back for gas when "Max" fills a native deposit. */
const GAS_RESERVE_WEI = 300_000_000_000_000n; // 0.0003 ETH

type Call = {
  address: Address;
  abi: Abi;
  functionName: string;
  args?: readonly unknown[];
  value?: bigint;
};

function StatusChip({ tone, children }: { tone: "sage" | "wheat" | "barn" | "muted"; children: ReactNode }) {
  const tones = {
    sage: "border-sage/60 bg-sage/15",
    wheat: "border-wheat/60 bg-wheat/20",
    barn: "border-barn/50 bg-barn/10",
    muted: "border-line bg-bg",
  } as const;
  return (
    <span className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-xs font-medium ${tones[tone]}`}>
      <span
        aria-hidden="true"
        className={`h-1.5 w-1.5 rounded-full ${
          tone === "sage" ? "bg-sage" : tone === "wheat" ? "bg-wheat-600" : tone === "barn" ? "bg-barn" : "bg-muted"
        }`}
      />
      {children}
    </span>
  );
}

function Stat({ label, value, hint }: { label: string; value: ReactNode; hint?: ReactNode }) {
  return (
    <div className="rounded-xl border border-line/70 bg-bg/60 px-3 py-2.5">
      <dt className="text-xs text-muted">{label}</dt>
      <dd className="mt-0.5 font-mono text-base font-semibold">{value}</dd>
      {hint && <p className="mt-0.5 text-xs text-muted">{hint}</p>}
    </div>
  );
}

export function SiloCard({
  silo,
  executorEverActive,
  bonusFunded,
  depositsPaused,
}: {
  silo: Address;
  executorEverActive?: boolean;
  bonusFunded?: boolean;
  depositsPaused?: boolean;
}) {
  const { address: account } = useAccount();
  const client = usePublicClient();
  const { info, isLoading, isError, refetch } = useSiloInfo(silo);
  const positions = useSiloPositions(silo, Number(info?.strategiesUsedCount ?? 0n));
  const rates = useLiveRates();
  const { writeContractAsync } = useWriteContract();
  const [tx, setTx] = useState<TxState>({ status: "idle" });
  const [depositInput, setDepositInput] = useState("");
  const [withdrawInput, setWithdrawInput] = useState("");
  const [schedule, setSchedule] = useState<number | undefined>(undefined);
  const [showDetails, setShowDetails] = useState(false);

  const asset = info ? assetByAddress(info.asset) : undefined;
  const isNative = asset?.native ?? false;
  const decimals = asset?.decimals ?? 18;
  const symbol = asset?.symbol ?? "TOKEN";
  const strategy = info ? lendingStrategyFor(info.asset) : undefined;

  const ethBalance = useBalance({ address: account, query: { enabled: Boolean(account) && isNative } });
  const tokenBalance = useReadContract({
    address: info?.asset,
    abi: erc20Abi,
    functionName: "balanceOf",
    args: account ? [account] : undefined,
    query: { enabled: Boolean(account && info) && !isNative },
  });
  const allowance = useReadContract({
    address: info?.asset,
    abi: erc20Abi,
    functionName: "allowance",
    args: account ? [account, silo] : undefined,
    query: { enabled: Boolean(account && info) && !isNative },
  });
  const weight = useReadContract({
    address: addresses.factory,
    abi: factoryAbi,
    functionName: "strategyMaxWeightBps",
    args: info && strategy ? [info.profileId, strategy.address] : undefined,
    query: { enabled: Boolean(info && strategy) },
  });

  // Start the schedule picker on the Vault's current schedule.
  useEffect(() => {
    if (info && schedule === undefined) setSchedule(info.claimSchedule);
  }, [info, schedule]);

  if (isLoading) {
    return (
      <div className="card animate-pulse p-5" aria-busy="true">
        <div className="h-5 w-40 rounded bg-line" />
        <div className="mt-4 grid grid-cols-2 gap-3 sm:grid-cols-4">
          {[0, 1, 2, 3].map((i) => (
            <div key={i} className="h-16 rounded-xl bg-line/60" />
          ))}
        </div>
      </div>
    );
  }
  if (isError || !info || !asset) {
    return (
      <div className="card p-5">
        <p className="text-sm text-muted">
          Could not read this Vault ({silo.slice(0, 10)}…). The network may be busy.{" "}
          <button type="button" className="underline" onClick={() => void refetch()}>
            Try again
          </button>
        </p>
      </div>
    );
  }

  const walletBalance = isNative ? ethBalance.data?.value : tokenBalance.data;
  const depositAmount = parseAmountInput(depositInput, decimals);
  const withdrawAmount = parseAmountInput(withdrawInput, decimals);
  const busy = tx.status === "pending" || tx.status === "submitted";

  const withdrawableNow = maxWithdrawable(info.principal, info.deployed, info.deployCapBps);
  const needsRecall = withdrawAmount !== undefined && withdrawAmount > withdrawableNow && info.deployed > 0n;
  const withdrawTooMuch = withdrawAmount !== undefined && withdrawAmount > info.principal;
  const depositBelowMin = depositAmount !== undefined && depositAmount < info.minDeposit;
  const depositAboveBalance = depositAmount !== undefined && walletBalance !== undefined && depositAmount > walletBalance;

  const deployedPct = info.principal > 0n ? Number((info.deployed * 10_000n) / info.principal) / 100 : 0;
  const { apy: liveApy, live } = strategyApy(info.asset, rates);
  const weightBps = weight.data ?? 0;
  const targetApy = effectiveApy(liveApy, weightBps, info.deployCapBps);
  const nowApy = currentVaultApy(liveApy, info.principal, info.deployed);
  const principalUnits = Number(formatUnits(info.principal, decimals));
  const yearlyAtTarget = targetApy !== undefined ? principalUnits * targetApy : undefined;
  const waitingForExecutor = info.principal > 0n && info.deployed === 0n && info.maxDeployable > 0n;
  // What the executor will actually deploy (mirrors plan_actions in executor.py):
  // min(room under the 20% cap, principal x profile weight - already deployed).
  const nextDeploy = plannedDeploy(info.principal, info.deployed, info.maxDeployable, weightBps);
  // Only decide once the profile weight has loaded, so the chip does not flash "Too small".
  const tooSmallToDeploy = waitingForExecutor && weight.data !== undefined && nextDeploy < minProfitableDeploy(info.asset);
  // Deployed above the profile weight (e.g. after a weight cut): the executor
  // only adds deploys, it never trims, so tell the owner to Harvest.
  const aboveWeight =
    weight.data !== undefined && info.deployed > 0n && info.deployed > (info.principal * BigInt(weightBps)) / 10_000n;

  async function refreshAll() {
    await Promise.all([
      refetch(),
      positions.refetch(),
      isNative ? ethBalance.refetch() : tokenBalance.refetch(),
      isNative ? Promise.resolve() : allowance.refetch(),
    ]);
  }

  /** Simulates, sends, and waits for one call. Throws with a friendly message on failure. */
  async function send(call: Call, prompt: string, step?: string) {
    if (!client || !account) throw new Error("Connect your wallet first.");
    setTx({ status: "pending", message: step ? `${step}: ${prompt}` : prompt });
    const { request } = await client.simulateContract({ account, ...call } as Parameters<typeof client.simulateContract>[0]);
    const hash = await writeContractAsync(request as Parameters<typeof writeContractAsync>[0]);
    setTx({ status: "submitted", hash, message: `${step ? `${step}: ` : ""}Submitted. Waiting for confirmation…` });
    const receipt = await client.waitForTransactionReceipt({ hash });
    if (receipt.status !== "success") throw new Error("The transaction failed on chain.");
    return hash;
  }

  async function flow(steps: () => Promise<`0x${string}`>, done: string, after?: () => void) {
    try {
      const hash = await steps();
      setTx({ status: "success", hash, message: done });
      after?.();
    } catch (error) {
      setTx({ status: "error", message: errorMessage(error) });
    } finally {
      void refreshAll();
    }
  }

  function handleDeposit() {
    if (!depositAmount) return;
    void flow(
      async () => {
        if (isNative) {
          return send(
            { address: silo, abi: siloAbi, functionName: "depositETH", value: depositAmount },
            "Confirm the deposit in your wallet…",
          );
        }
        const current = (await allowance.refetch()).data ?? 0n;
        if (current < depositAmount) {
          await send(
            { address: info!.asset, abi: erc20Abi, functionName: "approve", args: [silo, depositAmount] },
            `Approve ${symbol} in your wallet…`,
            "Step 1 of 2",
          );
        }
        return send(
          { address: silo, abi: siloAbi, functionName: "deposit", args: [depositAmount] },
          "Confirm the deposit in your wallet…",
          current < depositAmount ? "Step 2 of 2" : undefined,
        );
      },
      `Deposited ${formatAmount(depositAmount, decimals)} ${symbol}.`,
      () => setDepositInput(""),
    );
  }

  const withdrawFn = isNative ? "withdrawETH" : "withdraw";

  function handleWithdraw() {
    if (!withdrawAmount) return;
    void flow(
      () =>
        send(
          { address: silo, abi: siloAbi, functionName: withdrawFn, args: [withdrawAmount] },
          "Confirm the withdrawal in your wallet…",
        ),
      `Withdrew ${formatAmount(withdrawAmount, decimals)} ${symbol} to your wallet.`,
      () => setWithdrawInput(""),
    );
  }

  /** Recalls every strategy (booking earnings), then withdraws the requested amount, or everything. */
  function handleRecallAndWithdraw(all: boolean) {
    void flow(
      async () => {
        await send(
          { address: silo, abi: siloAbi, functionName: "recallAll" },
          "Confirm the recall in your wallet…",
          "Step 1 of 2",
        );
        const principal = (await client!.readContract({ address: silo, abi: siloAbi, functionName: "principal" })) as bigint;
        const amount = all || !withdrawAmount || withdrawAmount > principal ? principal : withdrawAmount;
        return send(
          { address: silo, abi: siloAbi, functionName: withdrawFn, args: [amount] },
          "Confirm the withdrawal in your wallet…",
          "Step 2 of 2",
        );
      },
      all ? "Recalled and withdrew everything to your wallet." : "Recalled and withdrew to your wallet.",
      () => setWithdrawInput(""),
    );
  }

  function handleHarvest() {
    void flow(
      () =>
        send(
          { address: silo, abi: siloAbi, functionName: "recallAll" },
          "Confirm the harvest in your wallet…",
        ),
      "Harvested. Earnings were added to your principal; the executor redeploys on its next run.",
    );
  }

  function fillDepositMax() {
    if (walletBalance === undefined) return;
    const max = isNative ? (walletBalance > GAS_RESERVE_WEI ? walletBalance - GAS_RESERVE_WEI : 0n) : walletBalance;
    setDepositInput(formatUnits(max, decimals));
  }

  return (
    <article className="card p-5 sm:p-6">
      {/* Header */}
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="min-w-0">
          <h3 className="font-display text-xl font-semibold">
            {symbol} Vault <span className="ml-1 text-base font-medium text-muted">· {profileLabel(info.profileId)}</span>
          </h3>
          <p className="mt-0.5 truncate">
            <AddressLink address={silo} />
          </p>
        </div>
        <div className="flex flex-wrap gap-2">
          {info.principal === 0n ? (
            <StatusChip tone="muted">Empty</StatusChip>
          ) : info.deployed > 0n ? (
            <StatusChip tone="sage">Earning</StatusChip>
          ) : tooSmallToDeploy ? (
            <StatusChip tone="wheat">Too small to deploy</StatusChip>
          ) : waitingForExecutor ? (
            <StatusChip tone="wheat">Waiting for executor</StatusChip>
          ) : (
            <StatusChip tone="muted">Idle</StatusChip>
          )}
          {depositsPaused && <StatusChip tone="barn">Deposits paused</StatusChip>}
        </div>
      </div>

      {/* Balances */}
      <dl className="mt-5 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
        <Stat label="Principal" value={`${formatAmount(info.principal, decimals)} ${symbol}`} />
        <Stat
          label="Withdrawable now"
          value={`${formatAmount(withdrawableNow, decimals)} ${symbol}`}
          hint={info.deployed > 0n ? "Recall to unlock the rest" : "All of it"}
        />
        <Stat
          label="Deployed"
          value={`${formatAmount(info.deployed, decimals)} ${symbol}`}
          hint={`${deployedPct.toFixed(1)}% · cap ${formatBps(info.deployCapBps)}`}
        />
        <Stat
          label="Unrealised earnings"
          value={`${formatAmount(positions.unrealised, decimals, 6)} ${symbol}`}
          hint="Booked on Harvest"
        />
      </dl>

      {/* Allocation bar */}
      <div className="mt-4">
        <div className="flex h-2.5 overflow-hidden rounded-full bg-line/70" role="img" aria-label={`${deployedPct.toFixed(1)}% deployed`}>
          <div className="bg-sage" style={{ width: `${deployedPct}%` }} />
          <div className="bg-wheat/70" style={{ width: `${Math.max(0, info.deployCapBps / 100 - deployedPct)}%` }} />
        </div>
        <div className="mt-1.5 flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted">
          <span className="flex items-center gap-1.5">
            <span className="h-2 w-2 rounded-full bg-sage" /> Deployed
          </span>
          <span className="flex items-center gap-1.5">
            <span className="h-2 w-2 rounded-full bg-wheat/70" /> Room under the {formatBps(info.deployCapBps)} cap
          </span>
          <span className="flex items-center gap-1.5">
            <span className="h-2 w-2 rounded-full bg-line" /> Always idle
          </span>
        </div>
      </div>

      {/* Realistic yield */}
      <div className="mt-4 rounded-xl border border-line/70 bg-bg/60 p-3.5 text-sm">
        <div className="flex flex-wrap items-baseline justify-between gap-2">
          <p className="font-medium">Realistic yield</p>
          <p className="text-xs text-muted">
            {strategy?.name} · {liveApy !== undefined ? `${formatPct(liveApy)} APY ${live ? "live" : "(last measured)"}` : "rate loading…"}
          </p>
        </div>
        <div className="mt-2 grid gap-2 sm:grid-cols-3">
          <p>
            <span className="block text-xs text-muted">Your Vault now</span>
            <span className="font-mono font-semibold">{nowApy !== undefined ? formatPct(nowApy) : "…"}</span>
          </p>
          <p>
            <span className="block text-xs text-muted">At {profileLabel(info.profileId)} target ({formatBps(weightBps)} deployed)</span>
            <span className="font-mono font-semibold">{targetApy !== undefined ? formatPct(targetApy) : "…"}</span>
          </p>
          <p>
            <span className="block text-xs text-muted">≈ per year at target</span>
            <span className="font-mono font-semibold">
              {yearlyAtTarget !== undefined ? `${yearlyAtTarget.toLocaleString("en-US", { maximumFractionDigits: isNative ? 6 : 2 })} ${symbol}` : "…"}
            </span>
          </p>
        </div>
        <p className="mt-2 text-xs text-muted">
          APY on your whole principal: only the deployed share earns, the rest stays idle so you can always withdraw it.
          Rates are variable and not guaranteed.
        </p>
        {aboveWeight && (
          <p className="mt-2 rounded-lg border border-wheat/60 bg-wheat/15 px-3 py-2 text-xs">
            Above {profileLabel(info.profileId)} weight. Harvest to rebalance. The executor only adds deploys; it
            never trims an existing position.
          </p>
        )}
        {waitingForExecutor && (
          <p className="mt-2 rounded-lg border border-wheat/60 bg-wheat/15 px-3 py-2 text-xs">
            {tooSmallToDeploy
              ? "Too small to deploy profitably yet; earns 0% until it grows. Your funds are safe and fully withdrawable."
              : executorEverActive === false
                ? "The protocol executor has not started deploying yet, so this Vault is idle and earning 0%. Your funds are safe and fully withdrawable."
                : `Up to ${formatAmount(nextDeploy, decimals)} ${symbol} is ready to be deployed. The executor places it on its next run; until then it earns 0%.`}
          </p>
        )}
      </div>

      {/* Actions */}
      <div className="mt-5 grid gap-5 md:grid-cols-2">
        <div>
          <label className="label" htmlFor={`deposit-${silo}`}>
            Deposit {symbol}
          </label>
          <div className="flex gap-2">
            <input
              id={`deposit-${silo}`}
              className="input"
              inputMode="decimal"
              placeholder="0.0"
              value={depositInput}
              onChange={(event) => setDepositInput(event.target.value)}
            />
            <button type="button" className="btn-secondary shrink-0 px-3" disabled={busy || walletBalance === undefined} onClick={fillDepositMax}>
              Max
            </button>
            <button
              type="button"
              className="btn-primary shrink-0"
              disabled={busy || !depositAmount || depositBelowMin || depositAboveBalance || depositsPaused === true}
              onClick={handleDeposit}
            >
              Deposit
            </button>
          </div>
          <p className={`mt-1 text-xs ${depositBelowMin || depositAboveBalance ? "text-barn" : "text-muted"}`}>
            {depositBelowMin
              ? `Minimum deposit is ${formatUnits(info.minDeposit, decimals)} ${symbol}.`
              : depositAboveBalance
                ? "That is more than your wallet holds."
                : `Minimum ${formatUnits(info.minDeposit, decimals)} ${symbol}`}
            {walletBalance !== undefined && !depositBelowMin && !depositAboveBalance && ` · Wallet: ${formatAmount(walletBalance, decimals)} ${symbol}`}
            {!isNative && depositAmount && (allowance.data ?? 0n) < depositAmount && !depositBelowMin && " · needs approval first"}
          </p>
        </div>

        <div>
          <label className="label" htmlFor={`withdraw-${silo}`}>
            Withdraw {symbol}
          </label>
          <div className="flex gap-2">
            <input
              id={`withdraw-${silo}`}
              className="input"
              inputMode="decimal"
              placeholder="0.0"
              value={withdrawInput}
              onChange={(event) => setWithdrawInput(event.target.value)}
            />
            <button
              type="button"
              className="btn-secondary shrink-0 px-3"
              disabled={busy || withdrawableNow === 0n}
              onClick={() => setWithdrawInput(formatUnits(withdrawableNow, decimals))}
            >
              Max
            </button>
            {needsRecall && !withdrawTooMuch ? (
              <button type="button" className="btn-primary shrink-0" disabled={busy} onClick={() => handleRecallAndWithdraw(false)}>
                Recall &amp; withdraw
              </button>
            ) : (
              <button
                type="button"
                className="btn-secondary shrink-0"
                disabled={busy || !withdrawAmount || withdrawTooMuch}
                onClick={handleWithdraw}
              >
                Withdraw
              </button>
            )}
          </div>
          <p className={`mt-1 text-xs ${withdrawTooMuch ? "text-barn" : "text-muted"}`}>
            {withdrawTooMuch
              ? "That is more than this Vault holds."
              : needsRecall
                ? `Only ${formatAmount(withdrawableNow, decimals)} ${symbol} can leave without a recall. "Recall & withdraw" does both (2 transactions).`
                : "Withdrawals go to your wallet and are never paused."}
          </p>
          {info.deployed > 0n && (
            <button
              type="button"
              className="mt-2 text-xs font-medium underline underline-offset-4"
              disabled={busy}
              onClick={() => handleRecallAndWithdraw(true)}
            >
              Withdraw everything (recall + withdraw)
            </button>
          )}
        </div>
      </div>

      <div className="mt-5 flex flex-wrap items-center gap-2 border-t border-line/70 pt-4">
        {info.deployed > 0n && (
          <button type="button" className="btn-secondary" disabled={busy} onClick={handleHarvest}>
            Harvest{positions.unrealised > 0n ? ` ${formatAmount(positions.unrealised, decimals, 6)} ${symbol}` : ""}
          </button>
        )}
        {info.creditedYield > 0n && (
          <button
            type="button"
            className="btn-primary"
            disabled={busy}
            onClick={() =>
              void flow(
                () => send({ address: silo, abi: siloAbi, functionName: "claimYield" }, "Confirm the claim in your wallet…"),
                "Bonus yield claimed to your wallet.",
              )
            }
          >
            Claim {formatAmount(info.creditedYield, decimals)} {symbol} bonus
          </button>
        )}
        <button
          type="button"
          className="ml-auto text-sm text-muted underline-offset-4 hover:text-fg hover:underline"
          aria-expanded={showDetails}
          onClick={() => setShowDetails((v) => !v)}
        >
          {showDetails ? "Hide details" : "Details & bonus settings"}
        </button>
      </div>

      {showDetails && (
        <div className="mt-3 grid gap-4 rounded-xl border border-line/70 bg-bg/60 p-4 text-sm md:grid-cols-2">
          <div>
            <p className="font-medium">Strategy positions</p>
            {positions.positions.length === 0 ? (
              <p className="mt-1 text-xs text-muted">Nothing deployed yet.</p>
            ) : (
              <ul className="mt-1 space-y-1">
                {positions.positions.map((p) => (
                  <li key={p.strategy} className="flex flex-wrap justify-between gap-2 text-xs">
                    <AddressLink address={p.strategy} />
                    <span className="font-mono">
                      {formatAmount(p.deployed, decimals, 6)} → {formatAmount(p.value, decimals, 6)} {symbol}
                    </span>
                  </li>
                ))}
              </ul>
            )}
          </div>
          <div>
            <p className="font-medium">Bonus yield</p>
            <p className="mt-1 text-xs text-muted">
              {bonusFunded === false
                ? "The bonus reserve is empty right now, so no bonus is being credited. Strategy earnings above are unaffected."
                : "Bonus yield is paid only from tokens the protocol has pre-funded into the reserve."}
            </p>
            <label className="label mt-3" htmlFor={`schedule-${silo}`}>
              Claim schedule
            </label>
            <div className="flex gap-2">
              <select
                id={`schedule-${silo}`}
                className="input w-auto"
                value={schedule ?? info.claimSchedule}
                onChange={(event) => setSchedule(Number(event.target.value))}
              >
                {SCHEDULES.map((label, index) => (
                  <option key={label} value={index}>
                    {label}
                  </option>
                ))}
              </select>
              <button
                type="button"
                className="btn-secondary"
                disabled={busy || schedule === undefined || schedule === info.claimSchedule}
                onClick={() =>
                  void flow(
                    () =>
                      send(
                        { address: silo, abi: siloAbi, functionName: "setClaimSchedule", args: [schedule ?? 0] },
                        "Confirm the schedule change in your wallet…",
                      ),
                    "Claim schedule updated.",
                  )
                }
              >
                Save
              </button>
            </div>
            <p className="mt-1 text-xs text-muted">Current: {SCHEDULES[info.claimSchedule] ?? "Manual"}</p>
          </div>
        </div>
      )}

      <TxStatus state={tx} />
    </article>
  );
}
