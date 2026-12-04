import { NextResponse } from "next/server";
import { createPublicClient, fallback, http, parseAbiItem } from "viem";
import { robinhoodChain } from "@/lib/config";

/** Allow the first cold scan enough time; cached responses are fast. */
export const maxDuration = 60;

/** Silo event: a strategy returned less than the settled amount; the shortfall was booked as a loss. */
const LOSS_REALIZED = parseAbiItem("event LossRealized(address indexed strategy, uint256 loss)");

/** First block scanned for LossRealized events (current factory deployment vicinity). */
const LOSS_SCAN_START_BLOCK = 127581985n;

type StrategyLossJson = { strategy: string; total: string; events: number };
type LossesPayload = { losses: StrategyLossJson[]; scannedToBlock: string };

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
  const byStrategy = new Map<string, { total: bigint; events: number }>();
  let size = 100_000n;
  for (let start = LOSS_SCAN_START_BLOCK; start <= latest; ) {
    const end = start + size - 1n > latest ? latest : start + size - 1n;
    try {
      const logs = await client.getLogs({ event: LOSS_REALIZED, fromBlock: start, toBlock: end });
      for (const log of logs) {
        const strategy = (log.args.strategy as string).toLowerCase();
        const prev = byStrategy.get(strategy) ?? { total: 0n, events: 0 };
        prev.total += log.args.loss as bigint;
        prev.events += 1;
        byStrategy.set(strategy, prev);
      }
      start = end + 1n;
    } catch (e) {
      if (size <= 5_000n) throw e;
      size /= 5n;
    }
  }

  return {
    losses: [...byStrategy.entries()].map(([strategy, v]) => ({
      strategy,
      total: v.total.toString(),
      events: v.events,
    })),
    scannedToBlock: latest.toString(),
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
