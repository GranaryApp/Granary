"use client";

import Link from "next/link";
import { useState, type ReactNode } from "react";

import { explorerAddressUrl, explorerTxUrl, links } from "@/lib/config";
import { shortAddress } from "@/lib/format";
import { footerColumns } from "@/lib/nav";

import { Logo } from "./Logo";
import { FenceSketch } from "./Sketches";

export function StatTile({ label, value, hint }: { label: string; value: ReactNode; hint?: string }) {
  return (
    <div className="card p-4">
      <p className="text-sm text-muted">{label}</p>
      <p className="mt-1 font-mono text-2xl font-semibold">{value}</p>
      {hint && <p className="mt-1 text-xs text-muted">{hint}</p>}
    </div>
  );
}

export function AddressLink({ address, label }: { address: string; label?: string }) {
  const url = explorerAddressUrl(address);
  const text = label ?? shortAddress(address);
  if (!url) return <span className="font-mono text-sm">{text}</span>;
  return (
    <a
      href={url}
      target="_blank"
      rel="noopener noreferrer"
      className="font-mono text-sm underline-offset-2 hover:underline"
    >
      {text}
    </a>
  );
}

export function CopyButton({ value, label = "Copy" }: { value: string; label?: string }) {
  const [copied, setCopied] = useState(false);
  return (
    <button
      type="button"
      className="chip hover:border-wheat"
      onClick={async () => {
        try {
          await navigator.clipboard.writeText(value);
          setCopied(true);
          setTimeout(() => setCopied(false), 1_500);
        } catch {
          setCopied(false);
        }
      }}
    >
      {copied ? "Copied" : label}
    </button>
  );
}

export type TxState =
  | { status: "idle" }
  | { status: "pending"; message: string }
  | { status: "submitted"; hash: string; message: string }
  | { status: "success"; hash: string; message: string }
  | { status: "error"; message: string };

/** Inline status line for a transaction, with an explorer link once a hash exists. */
export function TxStatus({ state }: { state: TxState }) {
  if (state.status === "idle") return null;

  const tone =
    state.status === "error"
      ? "border-barn/50 bg-barn/10"
      : state.status === "success"
        ? "border-sage/60 bg-sage/15"
        : "border-wheat/60 bg-wheat/15";
  const url = "hash" in state ? explorerTxUrl(state.hash) : undefined;

  return (
    <div
      className={`mt-3 rounded-xl border px-3 py-2 text-sm ${tone}`}
      role={state.status === "error" ? "alert" : "status"}
    >
      <span>{state.message}</span>
      {url && (
        <>
          {" "}
          <a href={url} target="_blank" rel="noopener noreferrer" className="font-medium underline">
            View on explorer
          </a>
        </>
      )}
    </div>
  );
}

export function Footer() {
  const columns = footerColumns();
  const year = new Date().getFullYear();

  return (
    <footer className="mt-24">
      <FenceSketch className="block h-16 w-full text-fg/80" />
      <div className="border-t border-line bg-card/40">
      <div className="relative mx-auto max-w-6xl px-4 pb-8 pt-14">
        <div className="grid grid-cols-2 gap-x-6 gap-y-12 md:grid-cols-[1.4fr_repeat(5,1fr)]">
          <div className="col-span-2 md:col-span-1">
            <Link href="/" className="flex items-center gap-2.5 font-display text-2xl font-semibold">
              <Logo size={36} />
              Granary
            </Link>
            <p className="mt-3 max-w-xs text-sm text-muted">
              Deposit. Earn. Withdraw anytime. Non-custodial Vaults and fully backed Indexes on Robinhood Chain.
            </p>
          </div>

          {columns.map((column) => (
            <div key={column.label}>
              <p className="font-display text-base font-semibold text-fg">{column.label}</p>
              <ul className="mt-4 space-y-3">
                {column.items.map((item) => (
                  <li key={item.href}>
                    {item.external ? (
                      <a
                        href={item.href}
                        target={item.href.startsWith("mailto:") ? undefined : "_blank"}
                        rel="noopener noreferrer"
                        className="text-sm text-muted transition hover:text-fg"
                      >
                        {item.label}
                      </a>
                    ) : (
                      <Link href={item.href} className="text-sm text-muted transition hover:text-fg">
                        {item.label}
                      </Link>
                    )}
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>

        <p className="mt-14 max-w-3xl text-xs leading-relaxed text-muted">
          Granary is non-custodial software. You control your Vault with your own wallet, and every contract is
          verified on{" "}
          <Link href="/docs#contracts" className="underline underline-offset-4 hover:text-fg">
            Sourcify
          </Link>
          . Yield is variable and is not guaranteed, and strategy
          deployments carry market and smart-contract risk.
        </p>

        <div className="mt-8 flex items-center justify-between gap-4 border-t border-line pt-6">
          <p className="text-sm text-muted">Granary &copy; {year}</p>
          <div className="flex items-center gap-2">
            {links.contactEmail && (
              <a
                href={`mailto:${links.contactEmail}`}
                aria-label="Email Granary"
                className="flex h-10 w-10 items-center justify-center rounded-full text-muted transition hover:text-fg"
              >
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true">
                  <rect x="3" y="5" width="18" height="14" rx="2" stroke="currentColor" strokeWidth="1.6" />
                  <path d="M4 7l8 6 8-6" stroke="currentColor" strokeWidth="1.6" strokeLinejoin="round" />
                </svg>
              </a>
            )}
            {(
              <a
                href={links.x || "#"}
                target="_blank"
                rel="noopener noreferrer"
                aria-label="Granary on X"
                className="flex h-10 w-10 items-center justify-center rounded-full text-muted transition hover:text-fg"
              >
                <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                  <path d="M18.9 1.2h3.7l-8.1 9.3L24 22.8h-7.5l-5.9-7.7-6.7 7.7H.2l8.7-9.9L0 1.2h7.7l5.3 7 5.9-7Zm-1.3 19.5h2L6.6 3.3H4.4l13.2 17.4Z" />
                </svg>
              </a>
            )}
            {(
              <a
                href={links.github || "#"}
                target="_blank"
                rel="noopener noreferrer"
                aria-label="Granary on GitHub"
                className="flex h-10 w-10 items-center justify-center rounded-full text-muted transition hover:text-fg"
              >
                <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                  <path d="M12 .5C5.7.5.5 5.7.5 12c0 5.1 3.3 9.4 7.9 10.9.6.1.8-.2.8-.6v-2c-3.2.7-3.9-1.5-3.9-1.5-.5-1.3-1.3-1.7-1.3-1.7-1-.7.1-.7.1-.7 1.2.1 1.8 1.2 1.8 1.2 1 1.8 2.7 1.3 3.4 1 .1-.8.4-1.3.7-1.6-2.6-.3-5.3-1.3-5.3-5.7 0-1.3.4-2.3 1.2-3.1-.1-.3-.5-1.5.1-3.1 0 0 1-.3 3.2 1.2a11 11 0 0 1 5.8 0C17.3 4.7 18.3 5 18.3 5c.6 1.6.2 2.8.1 3.1.8.8 1.2 1.8 1.2 3.1 0 4.4-2.7 5.4-5.3 1.6.4.4.8 1.1.8 2.2v3.2c0 .4.2.7.8.6A11.5 11.5 0 0 0 23.5 12C23.5 5.7 18.3.5 12 .5Z" />
                </svg>
              </a>
            )}
          </div>
        </div>
      </div>
      </div>
    </footer>
  );
}
