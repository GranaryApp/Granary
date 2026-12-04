import { STOCK_TOKENS } from "./config";

/** One print colour per allow-listed Stock Token, used for its badge and its share of allocation bars. */
const TONES = [
  { bar: "bg-wheat-500", badge: "border-wheat-600 bg-wheat-500/20 text-fg" },
  { bar: "bg-barn", badge: "border-barn bg-barn/15 text-fg" },
  { bar: "bg-sage", badge: "border-sage-600 bg-sage/20 text-fg" },
  { bar: "bg-loam dark:bg-oat", badge: "border-fg/60 bg-fg/10 text-fg" },
] as const;

export type TokenTone = (typeof TONES)[number];

export function toneForIndex(index: number): TokenTone {
  return TONES[((index % TONES.length) + TONES.length) % TONES.length];
}

export function toneForAddress(address: string): TokenTone {
  const index = STOCK_TOKENS.findIndex((token) => token.address.toLowerCase() === address.toLowerCase());
  return toneForIndex(index < 0 ? TONES.length - 1 : index);
}
