import { formatUnits, parseUnits } from "viem";

import { friendlyError } from "./errors";

export function shortAddress(address: string): string {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

/** Formats a token or ETH amount with a sensible number of digits. */
export function formatAmount(value: bigint, decimals = 18, maximumFractionDigits = 4): string {
  const asNumber = Number(formatUnits(value, decimals));
  if (asNumber === 0) return "0";
  if (asNumber < 10 ** -maximumFractionDigits) return `<${(10 ** -maximumFractionDigits).toFixed(maximumFractionDigits)}`;
  return asNumber.toLocaleString("en-US", { maximumFractionDigits });
}

/** Parses a user-typed amount into base units. Returns undefined for invalid input. */
export function parseAmountInput(value: string, decimals: number): bigint | undefined {
  const trimmed = value.trim();
  if (!trimmed) return undefined;
  try {
    const parsed = parseUnits(trimmed, decimals);
    return parsed > 0n ? parsed : undefined;
  } catch {
    return undefined;
  }
}

/** Formats basis points as a percentage string, e.g. 2000 -> "20%". */
export function formatBps(bps: number): string {
  const pct = bps / 100;
  return `${Number.isInteger(pct) ? pct : pct.toFixed(2)}%`;
}

/** Extracts a short, readable message from a wallet or contract error. */
export function errorMessage(error: unknown): string {
  return friendlyError(error);
}

/** Formats a fraction (0.034) as a percentage string ("3.40%"). */
export function formatPct(value: number, digits = 2): string {
  return `${(value * 100).toFixed(digits)}%`;
}

/** Human number for tiny token amounts: keeps 2 significant digits instead of rounding to 0. */
export function formatSmall(value: number, maxFractionDigits = 6): string {
  if (value === 0) return "0";
  const floor = 10 ** -maxFractionDigits;
  if (Math.abs(value) < floor) return `< ${floor.toFixed(maxFractionDigits)}`;
  if (Math.abs(value) >= 1) return value.toLocaleString("en-US", { maximumFractionDigits: 4 });
  return value.toLocaleString("en-US", { maximumSignificantDigits: 2, maximumFractionDigits: maxFractionDigits });
}
