"use client";

import { useEffect, useMemo, useState } from "react";
import { parseUnits, type Address } from "viem";
import { useAccount, useWaitForTransactionReceipt, useWriteContract } from "wagmi";

import { BasketCard } from "@/components/BasketCard";
import { TxStatus, type TxState } from "@/components/Common";
import { useBasketAddresses } from "@/hooks/useBaskets";
import { sheafFactoryAbi } from "@/lib/abis";
import { addresses, STOCK_TOKENS } from "@/lib/config";
import { errorMessage } from "@/lib/format";
import { toneForIndex } from "@/lib/tokens";
import { ConnectPrompt } from "@/components/ConnectPrompt";
import { PageHeader } from "@/components/PageHeader";
import { ProtocolStatusStrip } from "@/components/ProtocolStatusStrip";

interface TokenRow {
  selected: boolean;
  weightPct: string;
  unitAmount: string;
}

const INITIAL_ROWS: TokenRow[] = STOCK_TOKENS.map(() => ({ selected: false, weightPct: "", unitAmount: "" }));

export default function IndexesPage() {
  const { isConnected } = useAccount();
  const baskets = useBasketAddresses();
  const { writeContractAsync, isPending: isWriting } = useWriteContract();
  const [name, setName] = useState("");
  const [symbol, setSymbol] = useState("");
  const [rows, setRows] = useState<TokenRow[]>(INITIAL_ROWS);
  const [tx, setTx] = useState<TxState>({ status: "idle" });

  const selected = useMemo(
    () => rows.map((row, index) => ({ row, token: STOCK_TOKENS[index] })).filter((entry) => entry.row.selected),
    [rows],
  );

  const weightSum = selected.reduce((sum, entry) => sum + (Number(entry.row.weightPct) || 0), 0);
  const weightsValid = selected.length >= 2 && Math.abs(weightSum - 100) < 0.001;
  const unitAmountsValid = selected.every((entry) => {
    try {
      return parseUnits(entry.row.unitAmount.trim() || "0", entry.token.decimals) > 0n;
    } catch {
      return false;
    }
  });
  const formValid = name.trim().length > 0 && symbol.trim().length > 0 && weightsValid && unitAmountsValid;

  const lastHash = tx.status === "submitted" ? (tx.hash as `0x${string}`) : undefined;
  const receipt = useWaitForTransactionReceipt({
    hash: lastHash,
    query: { enabled: tx.status === "submitted" },
  });

  useEffect(() => {
    if (tx.status !== "submitted") return;
    if (receipt.isSuccess) {
      setTx({ status: "success", hash: tx.hash, message: "Index created." });
      void baskets.refetch?.();
    }
    if (receipt.isError) {
      setTx({ status: "error", message: "The transaction failed on chain." });
    }
    // baskets list refetch is best-effort; the list also refreshes on navigation.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tx, receipt.isSuccess, receipt.isError]);

  const busy = isWriting || tx.status === "pending" || tx.status === "submitted";

  function updateRow(index: number, patch: Partial<TokenRow>) {
    setRows((current) => current.map((row, i) => (i === index ? { ...row, ...patch } : row)));
  }

  function splitEvenly() {
    const picked = rows.map((row, index) => (row.selected ? index : -1)).filter((index) => index >= 0);
    if (picked.length < 2) return;
    const share = Math.floor((100 / picked.length) * 100) / 100;
    const last = Math.round((100 - share * (picked.length - 1)) * 100) / 100;
    setRows((current) =>
      current.map((row, index) => {
        const position = picked.indexOf(index);
        if (position < 0) return row;
        return { ...row, weightPct: String(position === picked.length - 1 ? last : share) };
      }),
    );
  }

  async function handleCreate() {
    if (!formValid) return;
    const tokens = selected.map((entry) => entry.token.address) as Address[];
    const weights = selected.map((entry) => Math.round(Number(entry.row.weightPct) * 100));
    const unitAmounts = selected.map((entry) => parseUnits(entry.row.unitAmount.trim(), entry.token.decimals));
    setTx({ status: "pending", message: "Confirm the index creation in your wallet…" });
    try {
      const hash = await writeContractAsync({
        address: addresses.sheafFactory,
        abi: sheafFactoryAbi,
        functionName: "createBasket",
        args: [name.trim(), symbol.trim(), tokens, weights, unitAmounts],
      });
      setTx({ status: "submitted", hash, message: "Transaction submitted. Waiting for confirmation…" });
    } catch (error) {
      setTx({ status: "error", message: errorMessage(error) });
    }
  }

  return (
    <div>
      <PageHeader section="Indexes" title="Indexes" mark="bundle">
        An Index is a fully backed basket of allow-listed Robinhood Stock Tokens. Bundle constituents into index
        units, or unbundle back into the underlying tokens at any time, always in kind, never priced by an oracle.
      </PageHeader>

      <ProtocolStatusStrip />

      <section aria-label="Indexes" className="mt-8">
        {baskets.isLoading ? (
          <p className="mt-4 text-sm text-muted">Loading indexes…</p>
        ) : baskets.error ? (
          <p className="mt-4 rounded-xl border border-barn/50 bg-barn/10 px-4 py-3 text-sm" role="alert">
            Could not load indexes. Check your connection and try again.
          </p>
        ) : baskets.basketAddresses.length === 0 ? (
          <p className="mt-4 text-sm text-muted">No indexes have been created yet. Be the first below.</p>
        ) : (
          <div className="mt-4 space-y-4">
            {baskets.basketAddresses.map((basket) => (
              <BasketCard key={basket} basket={basket} />
            ))}
          </div>
        )}
      </section>

      <section aria-label="Create an index" className="mt-12">
        <h2 className="font-display text-2xl font-semibold">Create an index</h2>
        <p className="mt-1 text-sm text-muted">
          Choose 2 to 10 allow-listed tokens. Weights are target weights and must sum to 100%. The binding backing is
          the amount of each token per index unit.
        </p>

        {!isConnected ? (
          <ConnectPrompt
            className="mt-4"
            title="Connect to build an Index"
            learnHref="/docs#indexes"
            learnLabel="How Indexes work"
            body="Pick 2 to 10 Stock Tokens, set a target weight for each and the exact amount behind every index unit. Creating the Index is one transaction."
          />
        ) : (
          <div className="card mt-4 p-6">
            <div className="grid gap-4 sm:grid-cols-2">
              <div>
                <label className="label" htmlFor="index-name">
                  Index name
                </label>
                <input
                  id="index-name"
                  className="input"
                  placeholder="e.g. Tech Harvest"
                  value={name}
                  onChange={(event) => setName(event.target.value)}
                />
              </div>
              <div>
                <label className="label" htmlFor="index-symbol">
                  Symbol
                </label>
                <input
                  id="index-symbol"
                  className="input"
                  placeholder="e.g. TECH"
                  value={symbol}
                  onChange={(event) => setSymbol(event.target.value)}
                />
              </div>
            </div>

            <div className="mt-6 flex flex-wrap items-end justify-between gap-3">
              <div>
                <p className="label mb-0">Constituents</p>
                <p className="text-xs text-muted">Tick a token to include it, then set its weight and the amount per unit.</p>
              </div>
              <button
                type="button"
                className="btn-secondary px-3 py-1.5 text-xs"
                disabled={selected.length < 2}
                onClick={splitEvenly}
              >
                Split evenly
              </button>
            </div>

            {/* Allocation bar: one segment per selected token; the empty part is what is still unassigned. */}
            <div className="mt-4" aria-hidden="true">
              <div className="flex h-3 overflow-hidden rounded-sm border border-line bg-bg">
                {rows.map((row, index) => {
                  const pct = row.selected ? Math.min(100, Math.max(0, Number(row.weightPct) || 0)) : 0;
                  if (pct === 0) return null;
                  return (
                    <span
                      key={STOCK_TOKENS[index].symbol}
                      className={`h-full border-r border-card last:border-r-0 ${toneForIndex(index).bar}`}
                      style={{ width: `${(pct / Math.max(100, weightSum)) * 100}%` }}
                    />
                  );
                })}
              </div>
              <div className="mt-1.5 flex justify-between font-mono text-[11px] text-muted">
                <span>0%</span>
                <span>50%</span>
                <span>100%</span>
              </div>
            </div>

            <div className="mt-4 overflow-hidden rounded-md border border-line">
              <div className="hidden grid-cols-[minmax(0,1.6fr)_minmax(0,1.4fr)_minmax(0,1fr)] gap-4 border-b border-line bg-bg/60 px-4 py-2 text-xs text-muted sm:grid">
                <span>Token</span>
                <span>Target weight</span>
                <span>Amount per index unit</span>
              </div>
              <ul className="divide-y divide-line">
                {STOCK_TOKENS.map((token, index) => {
                  const row = rows[index];
                  const tone = toneForIndex(index);
                  const weight = Number(row.weightPct) || 0;
                  return (
                    <li
                      key={token.symbol}
                      className={`grid gap-3 px-4 py-3.5 transition-colors sm:grid-cols-[minmax(0,1.6fr)_minmax(0,1.4fr)_minmax(0,1fr)] sm:items-center sm:gap-4 ${
                        row.selected ? "bg-wheat/10" : ""
                      }`}
                    >
                      <label className="flex cursor-pointer items-center gap-3">
                        <input
                          type="checkbox"
                          className="h-4 w-4 shrink-0 accent-barn"
                          checked={row.selected}
                          onChange={(event) =>
                            updateRow(index, {
                              selected: event.target.checked,
                              weightPct: event.target.checked ? row.weightPct : "",
                              unitAmount: event.target.checked ? row.unitAmount : "",
                            })
                          }
                        />
                        <span
                          className={`flex h-9 w-12 shrink-0 items-center justify-center rounded border font-mono text-xs font-semibold ${
                            row.selected ? tone.badge : "border-line text-muted"
                          }`}
                        >
                          {token.symbol}
                        </span>
                        <span className="min-w-0">
                          <span className="block truncate text-sm font-medium">{token.name.split(" \u00b7 ")[0]}</span>
                          <span className="block text-xs text-muted">Robinhood Stock Token</span>
                        </span>
                      </label>

                      <div className={`flex items-center gap-3 ${row.selected ? "" : "opacity-40"}`}>
                        <input
                          type="range"
                          min={0}
                          max={100}
                          step={1}
                          aria-label={`${token.symbol} weight`}
                          className="h-1.5 min-w-0 flex-1 cursor-pointer accent-barn disabled:cursor-not-allowed"
                          disabled={!row.selected}
                          value={Math.min(100, weight)}
                          onChange={(event) => updateRow(index, { weightPct: event.target.value })}
                        />
                        <div className="flex w-24 shrink-0 items-center rounded-md border border-line bg-bg focus-within:border-wheat">
                          <input
                            id={`weight-${token.symbol}`}
                            aria-label={`${token.symbol} weight in percent`}
                            className="w-full min-w-0 bg-transparent px-2 py-1.5 text-right font-mono text-sm outline-none disabled:cursor-not-allowed"
                            inputMode="decimal"
                            placeholder="0"
                            disabled={!row.selected}
                            value={row.weightPct}
                            onChange={(event) => updateRow(index, { weightPct: event.target.value })}
                          />
                          <span className="border-l border-line px-2 py-1.5 text-xs text-muted">%</span>
                        </div>
                      </div>

                      <div
                        className={`flex items-center rounded-md border border-line bg-bg focus-within:border-wheat ${
                          row.selected ? "" : "opacity-40"
                        }`}
                      >
                        <input
                          id={`unit-${token.symbol}`}
                          aria-label={`${token.symbol} amount per index unit`}
                          className="w-full min-w-0 bg-transparent px-2.5 py-1.5 text-right font-mono text-sm outline-none disabled:cursor-not-allowed"
                          inputMode="decimal"
                          placeholder={row.selected ? "e.g. 0.01" : "0"}
                          disabled={!row.selected}
                          value={row.unitAmount}
                          onChange={(event) => updateRow(index, { unitAmount: event.target.value })}
                        />
                        <span className="w-14 shrink-0 border-l border-line px-2 py-1.5 text-center font-mono text-xs text-muted">
                          {token.symbol}
                        </span>
                      </div>
                    </li>
                  );
                })}
              </ul>
              <div className="flex flex-wrap items-center justify-between gap-2 border-t border-line bg-bg/60 px-4 py-3 text-sm">
                <span className="text-muted">
                  {selected.length} of {STOCK_TOKENS.length} selected
                  {selected.length > 0 && selected.length < 2 && " \u00b7 pick at least 2"}
                </span>
                <span className="flex items-center gap-2">
                  <span className="text-muted">Total</span>
                  <span className={`font-mono font-semibold ${weightsValid ? "text-sage-600 dark:text-sage" : weightSum > 100 ? "text-barn" : ""}`}>
                    {Number.isInteger(weightSum) ? weightSum : weightSum.toFixed(2)}%
                  </span>
                  {selected.length >= 2 && (
                    <span className={`text-xs ${weightsValid ? "text-sage-600 dark:text-sage" : "text-muted"}`}>
                      {weightsValid
                        ? "ready"
                        : weightSum > 100
                          ? `${(weightSum - 100).toFixed(2)}% over`
                          : `${(100 - weightSum).toFixed(2)}% left`}
                    </span>
                  )}
                </span>
              </div>
            </div>

            <button type="button" className="btn-primary mt-5 w-full" disabled={busy || !formValid} onClick={handleCreate}>
              {busy ? "Creating…" : "Create index"}
            </button>

            <TxStatus state={tx} />
          </div>
        )}
      </section>
    </div>
  );
}
