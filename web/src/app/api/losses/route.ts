import { NextResponse } from "next/server";
import { createPublicClient, fallback, http, parseAbiItem } from "viem";
import { robinhoodChain } from "@/lib/config";

/** Allow the first cold scan enough time; cached responses are fast. */
export const maxDuration = 60;

/** Silo event: a strategy returned less than the settled amount; the shortfall was booked as a loss. */
const LOSS_REALIZED = parseAbiItem("event LossRealized(address indexed strategy, uint256 loss)");

/** Silo event (next-version contracts): a booked loss whose value was still held in the strategy at booking time. */
const LOSS_PROVISIONAL = parseAbiItem(
  "event LossProvisional(address indexed strategy, uint256 loss, uint256 residualValue)",
);

/** First block scanned for LossRealized events (current factory deployment vicinity). */
const LOSS_SCAN_START_BLOCK = 127581985n;

type StrategyLossJson = { strategy: string; total: string; events: number; provisional: string };
type LossesPayload = {
  losses: StrategyLossJson[];
  scannedToBlock: string;
  provisionalSupported: boolean;
  /** False when some block ranges could not be scanned after retries. Partial data must never be read as "no losses". */
  complete: boolean;
  skippedRanges: number;
};

/**
 * LossProvisional exists only in the next-version Silo contracts. Until that
 * factory is live, provisional figures are not "zero", they are not applicable:
 * the UI must say so instead of implying the current contracts were checked.
 * Flip to true at the next-version cutover.
 */
const PROVISIONAL_SUPPORTED = false;

const CACHE_TTL_MS = 300_000;
let cache: { at: number; payload: LossesPayload } | undefined;
let inflight: Promise<LossesPayload> | undefined;

async function scanLosses(): Promise<LossesPayload> {
  const client = createPublicClient({
    chain: robinhoodChain,
    transport: fallback([
      http("https://rpc.mainnet.chain.robinhood.com", { timeout: 20_000 }),
      http("https://robinhood.drpc.org", { timeout: 20_000 }),
    ]),
  });

  const latest = await client.getBlockNumber();
  const byStrategy = new Map<string, { total: bigint; events: number; provisional: bigint }>();

  // The public RPC caps getLogs at 30,000 blocks per request. Scan in 30k
  // chunks, a few at a time, one call per chunk for both events, so a cold
  // scan finishes well inside the function time budget.
  const CHUNK = 30_000n;
  const CONCURRENCY = 5;
  const ranges: [bigint, bigint][] = [];
  for (let start = LOSS_SCAN_START_BLOCK; start <= latest; start += CHUNK) {
    ranges.push([start, start + CHUNK - 1n > latest ? latest : start + CHUNK - 1n]);
  }

  let skippedRanges = 0;
  const scanRange = async (from: bigint, to: bigint): Promise<void> => {
    let size = to - from + 1n;
    for (let start = from; start <= to; ) {
      const end = start + size - 1n > to ? to : start + size - 1n;
      let done = false;
      for (let attempt = 0; attempt < 3 && !done; attempt++) {
        try {
          const logs = await client.getLogs({
            events: [LOSS_REALIZED, LOSS_PROVISIONAL],
            fromBlock: start,
            toBlock: end,
          });
          for (const log of logs) {
            const strategy = (log.args.strategy as string).toLowerCase();
            const prev = byStrategy.get(strategy) ?? { total: 0n, events: 0, provisional: 0n };
            if (log.eventName === "LossRealized") {
              prev.total += log.args.loss as bigint;
              prev.events += 1;
            } else {
              prev.provisional += log.args.loss as bigint;
            }
            byStrategy.set(strategy, prev);
          }
          done = true;
        } catch {
          if (attempt < 2) await new Promise((r) => setTimeout(r, 500 * (attempt + 1)));
        }
      }
      if (done) {
        start = end + 1n;
      } else if (size > 5_000n) {
        size /= 5n;
      } else {
        // Range unreadable after retries at minimum size: flag it, never silently treat it as empty.
        skippedRanges += 1;
        start = end + 1n;
      }
    }
  };

  for (let i = 0; i < ranges.length; i += CONCURRENCY) {
    await Promise.all(ranges.slice(i, i + CONCURRENCY).map(([from, to]) => scanRange(from, to)));
  }

  return {
    losses: [...byStrategy.entries()].map(([strategy, v]) => ({
      strategy,
      total: v.total.toString(),
      events: v.events,
      provisional: v.provisional.toString(),
    })),
    scannedToBlock: latest.toString(),
    provisionalSupported: PROVISIONAL_SUPPORTED,
    complete: skippedRanges === 0,
    skippedRanges,
  };
}

export async function GET() {
  try {
    if (!cache || Date.now() - cache.at > CACHE_TTL_MS) {
      inflight ??= scanLosses()
        .then((payload) => {
          cache = { at: Date.now(), payload };
          return payload;
        })
        .finally(() => {
          inflight = undefined;
        });
      await inflight;
    }
    return NextResponse.json(cache!.payload, {
      headers: { "Cache-Control": "public, s-maxage=300, stale-while-revalidate=600" },
    });
  } catch {
    return NextResponse.json({ error: "loss scan unavailable" }, { status: 502 });
  }
}
