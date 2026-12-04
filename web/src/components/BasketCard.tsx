"use client";

import { useEffect, useState } from "react";
import { formatUnits, type Address } from "viem";
import { useAccount, usePublicClient, useReadContracts, useWaitForTransactionReceipt, useWriteContract } from "wagmi";

import { TxStatus, type TxState } from "@/components/Common";
import { useBasketInfo } from "@/hooks/useBaskets";
import { useTokenScans, type TokenScan } from "@/hooks/useTokenScans";
import { erc20Abi, quoterV2Abi, sheafBasketAbi, swapRouter02Abi } from "@/lib/abis";
import { addresses, externalAddresses, stockByAddress } from "@/lib/config";
import { errorMessage, formatAmount, formatBps, parseAmountInput } from "@/lib/format";
import { toneForAddress } from "@/lib/tokens";

export function BasketCard({ basket }: { basket: Address }) {
  const { address: account } = useAccount();
  const client = usePublicClient();
  const { info, isLoading, refetch } = useBasketInfo(basket);
  const { writeContractAsync, isPending: isWriting } = useWriteContract();
  const [tx, setTx] = useState<TxState>({ status: "idle" });
  const [bundleInput, setBundleInput] = useState("");
  const [unbundleInput, setUnbundleInput] = useState("");

  const constituents = info?.constituents ?? [];
  const { scans, isLoading: scansLoading } = useTokenScans(constituents.map((c) => c.token));
  const bundleUnits = parseAmountInput(bundleInput, 18);
  const unbundleUnits = parseAmountInput(unbundleInput, 18);

  const preview = useReadContracts({
    contracts: [
      ...(bundleUnits
        ? [{ address: basket, abi: sheafBasketAbi, functionName: "previewBundle" as const, args: [bundleUnits] as const }]
        : []),
      ...(unbundleUnits
        ? [
            {
              address: basket,
              abi: sheafBasketAbi,
              functionName: "previewUnbundle" as const,
              args: [unbundleUnits] as const,
            },
          ]
        : []),
    ],
    query: { enabled: Boolean(bundleUnits || unbundleUnits) },
  });

  const owedReads = useReadContracts({
    contracts: constituents.map((constituent) => ({
      address: basket,
      abi: sheafBasketAbi,
      functionName: "owed" as const,
      args: [account as Address, constituent.token] as const,
    })),
    query: { enabled: Boolean(account) && constituents.length > 0 },
  });

  const lastHash = tx.status === "submitted" ? (tx.hash as `0x${string}`) : undefined;
  const receipt = useWaitForTransactionReceipt({
    hash: lastHash,
    query: { enabled: tx.status === "submitted" },
  });

  useEffect(() => {
    if (tx.status === "submitted" && receipt.isSuccess) {
      setTx({ status: "success", hash: tx.hash, message: "Transaction confirmed." });
      void refetch();
      void owedReads.refetch();
    }
    if (tx.status === "submitted" && receipt.isError) {
      setTx({ status: "error", message: "The transaction failed on chain." });
    }
  }, [tx, receipt.isSuccess, receipt.isError, refetch, owedReads]);

  const payoutForUnbundle =
    unbundleUnits && preview.data?.[bundleUnits ? 1 : 0]?.status === "success"
      ? (preview.data[bundleUnits ? 1 : 0].result as bigint[])
      : undefined;

  // Unbundle & sell: quote each payout token into USDG on Uniswap V3.
  const FEE_TIERS = [500, 3000, 100, 10000] as const;
  const sellQuotes = useReadContracts({
    contracts: (payoutForUnbundle ?? []).flatMap((amount, i) =>
      amount > 0n
        ? FEE_TIERS.map((fee) => ({
            address: externalAddresses.uniswapQuoterV2,
            abi: quoterV2Abi,
            functionName: "quoteExactInputSingle" as const,
            args: [
              {
                tokenIn: constituents[i].token,
                tokenOut: addresses.usdg,
                amountIn: amount,
                fee,
                sqrtPriceLimitX96: 0n,
              },
            ] as const,
          }))
        : [],
    ),
    query: { enabled: Boolean(payoutForUnbundle && payoutForUnbundle.some((a) => a > 0n)) },
  });

  if (isLoading) {
    return (
      <div className="card p-5">
        <p className="text-sm text-muted">Loading index…</p>
      </div>
    );
  }
  if (!info) {
    return (
      <div className="card p-5">
        <p className="text-sm text-muted">Could not read this basket.</p>
      </div>
    );
  }

  const busy = isWriting || tx.status === "pending" || tx.status === "submitted";
  const requiredForBundle =
    bundleUnits && preview.data?.[0]?.status === "success" ? (preview.data[0].result as bigint[]) : undefined;
  // First successful quote per constituent, in fee-tier priority order.
  const sellPlan: ({ fee: number; amountOut: bigint } | undefined)[] = constituents.map((_, i) => {
    const amount = payoutForUnbundle?.[i];
    if (!amount || amount === 0n) return undefined;
    const base = (payoutForUnbundle ?? []).slice(0, i).filter((a) => a > 0n).length * FEE_TIERS.length;
    for (let t = 0; t < FEE_TIERS.length; t++) {
      const item = sellQuotes.data?.[base + t];
      if (item?.status === "success") {
        const [amountOut] = item.result as unknown as [bigint, bigint, number, bigint];
        return { fee: FEE_TIERS[t], amountOut };
      }
    }
    return undefined;
  });
  const sellEstimate = sellPlan.reduce<bigint | undefined>((sum, plan, i) => {
    const amount = payoutForUnbundle?.[i];
    if (!amount || amount === 0n) return sum;
    if (!plan) return undefined;
    return (sum ?? 0n) + plan.amountOut;
  }, 0n);

  async function run(steps: () => Promise<`0x${string}`>, pendingMessage: string) {
    setTx({ status: "pending", message: pendingMessage });
    try {
      const hash = await steps();
      setTx({ status: "submitted", hash, message: "Transaction submitted. Waiting for confirmation…" });
    } catch (error) {
      setTx({ status: "error", message: errorMessage(error) });
    }
  }

  async function handleBundle() {
    if (!bundleUnits || !requiredForBundle) return;
    await run(async () => {
      if (!client || !account) throw new Error("Connect your wallet first.");
      for (let i = 0; i < constituents.length; i++) {
        const token = constituents[i].token;
        const current = (await client.readContract({
          address: token,
          abi: erc20Abi,
          functionName: "allowance",
          args: [account, basket],
        })) as bigint;
        if (current >= requiredForBundle[i]) continue;
        setTx({ status: "pending", message: `Approve ${stockByAddress(token)?.symbol ?? "token"} (${i + 1} of ${constituents.length}) in your wallet…` });
        const approveHash = await writeContractAsync({
          address: token,
          abi: erc20Abi,
          functionName: "approve",
          args: [basket, requiredForBundle[i]],
        });
        // Wait for each approval to land, otherwise bundle() can run before the allowance exists.
        await client.waitForTransactionReceipt({ hash: approveHash });
      }
      setTx({ status: "pending", message: "Confirm bundling in your wallet…" });
      const { request } = await client.simulateContract({
        account,
        address: basket,
        abi: sheafBasketAbi,
        functionName: "bundle",
        args: [bundleUnits],
      });
      return writeContractAsync(request);
    }, "Checking approvals…");
  }

  async function handleUnbundleSell() {
    if (!unbundleUnits || !payoutForUnbundle || sellEstimate === undefined) return;
    await run(async () => {
      if (!client || !account) throw new Error("Connect your wallet first.");
      const router = externalAddresses.uniswapSwapRouter02;

      const balanceOf = async (token: Address) =>
        (await client.readContract({ address: token, abi: erc20Abi, functionName: "balanceOf", args: [account] })) as bigint;
      const before = await Promise.all(constituents.map((c) => balanceOf(c.token)));

      setTx({ status: "pending", message: "Confirm the unbundle in your wallet…" });
      const { request: unbundleRequest } = await client.simulateContract({
        account,
        address: basket,
        abi: sheafBasketAbi,
        functionName: "unbundle",
        args: [unbundleUnits],
      });
      const unbundleHash = await writeContractAsync(unbundleRequest);
      await client.waitForTransactionReceipt({ hash: unbundleHash });

      const after = await Promise.all(constituents.map((c) => balanceOf(c.token)));
      let lastHash: `0x${string}` = unbundleHash;

      for (let i = 0; i < constituents.length; i++) {
        const received = after[i] - before[i];
        if (received <= 0n) continue;
        const token = constituents[i].token;
        const symbol = stockByAddress(token)?.symbol ?? "token";

        // Fresh quote for the amount actually received, same fee tier as the preview.
        let plan = sellPlan[i];
        if (!plan) throw new Error(`No Uniswap quote for ${symbol}. Unbundle done; sell manually if you wish.`);
        try {
          const { result } = await client.simulateContract({
            account,
            address: externalAddresses.uniswapQuoterV2,
            abi: quoterV2Abi,
            functionName: "quoteExactInputSingle",
            args: [{ tokenIn: token, tokenOut: addresses.usdg, amountIn: received, fee: plan.fee, sqrtPriceLimitX96: 0n }],
          });
          const [amountOut] = result as unknown as [bigint, bigint, number, bigint];
          plan = { fee: plan.fee, amountOut };
        } catch {
          // Keep the preview quote as the reference; the 1% guard below still applies.
        }

        const allowance = (await client.readContract({
          address: token,
          abi: erc20Abi,
          functionName: "allowance",
          args: [account, router],
        })) as bigint;
        if (allowance < received) {
          setTx({ status: "pending", message: `Approve ${symbol} for the Uniswap router…` });
          const approveHash = await writeContractAsync({
            address: token,
            abi: erc20Abi,
            functionName: "approve",
            args: [router, received],
          });
          await client.waitForTransactionReceipt({ hash: approveHash });
        }

        setTx({ status: "pending", message: `Sell ${symbol} for USDG in your wallet…` });
        const { request } = await client.simulateContract({
          account,
          address: router,
          abi: swapRouter02Abi,
          functionName: "exactInputSingle",
          args: [
            {
              tokenIn: token,
              tokenOut: addresses.usdg,
              fee: plan.fee,
              recipient: account,
              amountIn: received,
              amountOutMinimum: (plan.amountOut * 99n) / 100n,
              sqrtPriceLimitX96: 0n,
            },
          ],
        });
        lastHash = await writeContractAsync(request);
        await client.waitForTransactionReceipt({ hash: lastHash });
      }
      return lastHash;
    }, "Preparing the unbundle…");
  }

  return (
    <article className="card overflow-hidden">
      <div className="flex flex-wrap items-start justify-between gap-4 p-5 pb-4">
        <div className="flex items-center gap-4">
          <div className="flex gap-1.5" aria-hidden="true">
            {constituents.map((constituent) => (
              <span
                key={constituent.token}
                className={`flex h-10 w-12 items-center justify-center rounded border font-mono text-xs font-semibold ${toneForAddress(constituent.token).badge}`}
              >
                {stockByAddress(constituent.token)?.symbol ?? "?"}
              </span>
            ))}
          </div>
          <div>
            <h3 className="font-display text-xl font-semibold">
              {info.name} <span className="font-normal text-muted">{info.symbol}</span>
            </h3>
            <p className="mt-0.5 font-mono text-xs text-muted">
              {basket.slice(0, 10)}…{basket.slice(-6)}
            </p>
          </div>
        </div>
        <span className="chip">Mint fee {formatBps(info.mintFeeBps)}</span>
      </div>

      {/* Composition by target weight. */}
      <div className="mx-5 flex h-2.5 overflow-hidden rounded-sm" aria-hidden="true">
        {constituents.map((constituent) => (
          <span
            key={constituent.token}
            className={`h-full border-r-2 border-card last:border-r-0 ${toneForAddress(constituent.token).bar}`}
            style={{ width: `${constituent.weightBps / 100}%` }}
          />
        ))}
      </div>

      <div className="mt-5 grid border-y border-line bg-bg/50 sm:grid-cols-[minmax(0,14rem)_1fr]">
        <dl className="grid grid-cols-2 gap-4 border-b border-line p-5 text-sm sm:grid-cols-1 sm:border-b-0 sm:border-r">
          <div>
            <dt className="text-muted">Units in existence</dt>
            <dd className="mt-0.5 font-mono text-lg font-semibold">{formatAmount(info.totalSupply, 18)}</dd>
          </div>
          <div>
            <dt className="text-muted">Your units</dt>
            <dd className="mt-0.5 font-mono text-lg font-semibold">
              {info.myBalance !== undefined ? formatAmount(info.myBalance, 18) : <span className="text-sm font-normal text-muted">Connect a wallet</span>}
            </dd>
          </div>
        </dl>
        <div className="overflow-x-auto px-5 py-3">
          <table className="w-full text-left text-sm">
            <thead>
              <tr className="text-xs text-muted">
                <th className="py-2 pr-3 font-medium">Constituent</th>
                <th className="py-2 pr-3 text-right font-medium">Target weight</th>
                <th className="py-2 text-right font-medium">Backing per unit</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-line">
              {constituents.map((constituent) => {
                const stock = stockByAddress(constituent.token);
                return (
                  <tr key={constituent.token}>
                    <td className="py-2.5 pr-3">
                      <span className="flex items-center gap-2.5">
                        <span className={`h-2.5 w-2.5 rounded-sm ${toneForAddress(constituent.token).bar}`} aria-hidden="true" />
                        <span className="font-medium">{stock?.symbol ?? constituent.token}</span>
                        <span className="hidden text-xs text-muted sm:inline">{stock?.name.split(" · ")[0]}</span>
                      </span>
                    </td>
                    <td className="py-2.5 pr-3 text-right font-mono">{formatBps(constituent.weightBps)}</td>
                    <td className="py-2.5 text-right font-mono">
                      {formatUnits(constituent.unitAmount, stock?.decimals ?? 18)} {stock?.symbol}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>

      <TokenScanSection constituents={constituents} scans={scans} isLoading={scansLoading} />

      <div className="px-5 pb-5">
      {account && (
        <div className="mt-5 grid gap-4 md:grid-cols-2">
          <div>
            <label className="label" htmlFor={`bundle-${basket}`}>
              Bundle units
            </label>
            <div className="flex gap-2">
              <input
                id={`bundle-${basket}`}
                className="input"
                inputMode="decimal"
                placeholder="0.0"
                value={bundleInput}
                onChange={(event) => setBundleInput(event.target.value)}
              />
              <button
                type="button"
                className="btn-primary shrink-0"
                disabled={busy || !bundleUnits || !requiredForBundle}
                onClick={handleBundle}
              >
                Bundle
              </button>
            </div>
            {requiredForBundle && (
              <p className="mt-1 text-xs text-muted">
                Requires{" "}
                {constituents
                  .map(
                    (constituent, i) =>
                      `${formatAmount(requiredForBundle[i], stockByAddress(constituent.token)?.decimals ?? 18)} ${
                        stockByAddress(constituent.token)?.symbol ?? ""
                      }`,
                  )
                  .join(" + ")}
                . The mint fee is taken in index units.
              </p>
            )}
          </div>

          <div>
            <label className="label" htmlFor={`unbundle-${basket}`}>
              Unbundle units
            </label>
            <div className="flex gap-2">
              <input
                id={`unbundle-${basket}`}
                className="input"
                inputMode="decimal"
                placeholder="0.0"
                value={unbundleInput}
                onChange={(event) => setUnbundleInput(event.target.value)}
              />
              {info.myBalance !== undefined && info.myBalance > 0n && (
                <button
                  type="button"
                  className="btn-secondary shrink-0"
                  disabled={busy}
                  onClick={() => setUnbundleInput(formatUnits(info.myBalance!, 18))}
                >
                  Max
                </button>
              )}
              <button
                type="button"
                className="btn-secondary shrink-0"
                disabled={busy || !unbundleUnits}
                onClick={() =>
                  run(
                    () =>
                      writeContractAsync({
                        address: basket,
                        abi: sheafBasketAbi,
                        functionName: "unbundle",
                        args: [unbundleUnits!],
                      }),
                    "Confirm the unbundle in your wallet…",
                  )
                }
              >
                Unbundle
              </button>
            </div>
            {payoutForUnbundle && (
              <p className="mt-1 text-xs text-muted">
                Returns{" "}
                {constituents
                  .map(
                    (constituent, i) =>
                      `${formatAmount(payoutForUnbundle[i], stockByAddress(constituent.token)?.decimals ?? 18)} ${
                        stockByAddress(constituent.token)?.symbol ?? ""
                      }`,
                  )
                  .join(" + ")}
                . Redemption is in kind: you receive the stock tokens themselves. Unbundling is free and can never
                be paused.
              </p>
            )}
            {payoutForUnbundle && (
              <div className="mt-2">
                <button
                  type="button"
                  className="btn-primary w-full"
                  disabled={busy || sellEstimate === undefined}
                  onClick={handleUnbundleSell}
                >
                  Unbundle &amp; sell for USDG
                </button>
                <p className="mt-1 text-xs text-muted">
                  {sellEstimate !== undefined
                    ? `≈ ${formatAmount(sellEstimate, 6)} USDG at current Uniswap prices, with a 1% slippage guard. Each step is simulated and signed by your wallet.`
                    : sellQuotes.isLoading
                      ? "Fetching Uniswap quotes…"
                      : "No Uniswap quote available for one of the constituents right now."}
                </p>
              </div>
            )}
          </div>
        </div>
      )}

      {account &&
        constituents.map((constituent, i) => {
          const owed = owedReads.data?.[i]?.status === "success" ? (owedReads.data[i].result as bigint) : 0n;
          if (owed === 0n) return null;
          const stock = stockByAddress(constituent.token);
          return (
            <div
              key={`owed-${constituent.token}`}
              className="mt-3 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-wheat/60 bg-wheat/15 px-3 py-2 text-sm"
            >
              <span>
                Held back from an earlier redemption: {formatAmount(owed, stock?.decimals ?? 18)} {stock?.symbol}
              </span>
              <button
                type="button"
                className="btn-secondary py-1.5"
                disabled={busy}
                onClick={() =>
                  run(
                    () =>
                      writeContractAsync({
                        address: basket,
                        abi: sheafBasketAbi,
                        functionName: "claimOwed",
                        args: [constituent.token],
                      }),
                    "Confirm the claim in your wallet…",
                  )
                }
              >
                Claim
              </button>
            </div>
          );
        })}

      <TxStatus state={tx} />
      {!account && <p className="pt-4 text-sm text-muted">Connect a wallet to bundle or unbundle this Index.</p>}
      </div>
    </article>
  );
}

function scanFlag(value: string | undefined): string {
  if (value === undefined) return "Not reported";
  return value === "1" ? "Yes" : "No";
}

function scanTax(value: string | undefined): string {
  if (value === undefined) return "Not reported";
  const n = Number(value);
  return Number.isFinite(n) ? `${(n * 100).toFixed(n === 0 ? 0 : 2)}%` : value;
}

function TokenScanSection({
  constituents,
  scans,
  isLoading,
}: {
  constituents: { token: Address }[];
  scans: Record<string, TokenScan>;
  isLoading: boolean;
}) {
  if (constituents.length === 0) return null;
  return (
    <div className="border-b border-line px-5 py-4">
      <p className="text-sm font-medium">Independent token scan</p>
      <p className="mt-1 text-xs text-muted">
        Scanned by GoPlus Security, an independent third party. Tokenized stocks are issued and
        controlled by their issuer, so issuer controls such as a proxy contract are expected and
        shown as facts, not verdicts.
      </p>
      {isLoading ? (
        <p className="mt-3 text-sm text-muted">Scanning tokens…</p>
      ) : (
        <div className="mt-3 grid gap-3 sm:grid-cols-2">
          {constituents.map((constituent) => {
            const scan = scans[constituent.token.toLowerCase()];
            const symbol = stockByAddress(constituent.token)?.symbol ?? scan?.symbol ?? "Token";
            if (!scan) {
              return (
                <div key={constituent.token} className="rounded-xl border border-line px-3 py-2 text-sm">
                  <span className="font-medium">{symbol}</span>
                  <span className="text-muted">: scan unavailable right now.</span>
                </div>
              );
            }
            const rows: [string, string][] = [
              ["Honeypot", scanFlag(scan.isHoneypot)],
              ["Buy tax", scanTax(scan.buyTax)],
              ["Sell tax", scanTax(scan.sellTax)],
              ["Cannot buy", scanFlag(scan.cannotBuy)],
              ["Open source", scanFlag(scan.isOpenSource)],
              ["Proxy contract", scanFlag(scan.isProxy)],
              ["Issuer can mint", scanFlag(scan.isMintable)],
              ["Transfers pausable", scanFlag(scan.transferPausable)],
              ["Ownership reclaimable", scanFlag(scan.canTakeBackOwnership)],
              ["Hidden owner", scanFlag(scan.hiddenOwner)],
              ["Self-destruct", scanFlag(scan.selfdestruct)],
              [
                "Holders",
                scan.holderCount !== undefined ? Number(scan.holderCount).toLocaleString("en-US") : "Not reported",
              ],
            ];
            return (
              <div key={constituent.token} className="rounded-xl border border-line px-3 py-2">
                <p className="text-sm font-medium">{symbol}</p>
                <dl className="mt-1.5 grid grid-cols-2 gap-x-3 gap-y-1 text-xs">
                  {rows.map(([label, value]) => (
                    <div key={label} className="flex items-baseline justify-between gap-2">
                      <dt className="text-muted">{label}</dt>
                      <dd className="font-mono">{value}</dd>
                    </div>
                  ))}
                </dl>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
