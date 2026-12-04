import { NextResponse } from "next/server";
import { createPublicClient, http, parseAbiItem, parseAbi, type Hex } from "viem";
import { robinhoodChain, addresses } from "@/lib/config";

/** Allow the first cold scan enough time; cached responses are fast. */
export const maxDuration = 60;

const CALL_SCHEDULED = parseAbiItem(
  "event CallScheduled(bytes32 indexed id, uint256 indexed index, address target, uint256 value, bytes data, bytes32 predecessor, uint256 delay)",
);
const CALL_EXECUTED = parseAbiItem(
  "event CallExecuted(bytes32 indexed id, uint256 indexed index, address target, uint256 value, bytes data)",
);
const CALL_CANCELLED = parseAbiItem("event CallCancelled(bytes32 indexed id)");

const TIMELOCK_READ_ABI = parseAbi([
  "function getTimestamp(bytes32 id) view returns (uint256)",
  "function isOperationReady(bytes32 id) view returns (bool)",
]);

/** First block scanned (current factory deployment vicinity, same as the losses scan). */
const SCAN_START_BLOCK = 127581985n;

/** Human-readable names for the selectors that can appear in Granary timelock batches. */
const SELECTOR_NAMES: Record<string, string> = {
  "0x79ba5097": "acceptOwnership()",
  "0xabfc0e03": "setYieldReserve(address)",
  "0x57a2da01": "setStrategyApproval(profile, strategy, approved, maxWeightBps)",
  "0x8da5cb5b": "owner()",
  "0xf2fde38b": "transferOwnership(address)",
  "0x2539c8a3": "setDepositsPaused(bool)",
  "0x1f7b6d97": "setExecutor(address)",
  "0x5c2b8f9d": "setGuardian(address)",
  "0x7e9c1e0f": "setCaps(asset, siloCap, globalCap)",
  "0x9b4f8e2a": "setMinDeposit(asset, amount)",
  "0x3c6d4e1b": "setAssetSupported(asset, supported)",
};

type QueueCall = { target: string; fn: string };
type QueueOp = { id: string; calls: QueueCall[]; readyAt: string; ready: boolean };
type QueuePayload = { ops: QueueOp[]; scannedToBlock: string };

const CACHE_TTL_MS = 300_000;
let cache: { at: number; payload: QueuePayload } | undefined;
let inflight: Promise<QueuePayload> | undefined;

async function scanQueue(): Promise<QueuePayload> {
  // Public RPC only: the dRPC fallback rejects eth_getLogs, so including it
  // turns a transient public-RPC failure into a hard error.
  const client = createPublicClient({
    chain: robinhoodChain,
    transport: http("https://rpc.mainnet.chain.robinhood.com", { timeout: 20_000, retryCount: 3, retryDelay: 1_000 }),
  });

  const latest = await client.getBlockNumber();
  const scheduled = new Map<string, Map<number, QueueCall>>();
  const done = new Set<string>();

  const CHUNK = 30_000n;
  const CONCURRENCY = 3;
  const ranges: [bigint, bigint][] = [];
  for (let start = SCAN_START_BLOCK; start <= latest; start += CHUNK) {
    ranges.push([start, start + CHUNK - 1n > latest ? latest : start + CHUNK - 1n]);
  }

  const scanRange = async (from: bigint, to: bigint): Promise<void> => {
    let size = to - from + 1n;
    for (let start = from; start <= to; ) {
      const end = start + size - 1n > to ? to : start + size - 1n;
      try {
        const logs = await client.getLogs({
          address: addresses.timelock,
          events: [CALL_SCHEDULED, CALL_EXECUTED, CALL_CANCELLED],
          fromBlock: start,
          toBlock: end,
        });
        for (const log of logs) {
          const id = log.args.id as Hex;
          if (log.eventName === "CallScheduled") {
            const idx = Number(log.args.index);
            const data = (log.args.data ?? "0x") as Hex;
            const selector = data.slice(0, 10).toLowerCase();
            const fn = SELECTOR_NAMES[selector] ?? `call ${selector}`;
            if (!scheduled.has(id)) scheduled.set(id, new Map());
            scheduled.get(id)!.set(idx, { target: log.args.target as string, fn });
          } else {
            done.add(id);
          }
        }
        start = end + 1n;
      } catch (e) {
        if (size <= 5_000n) throw e;
        size /= 5n;
      }
    }
  };

  for (let i = 0; i < ranges.length; i += CONCURRENCY) {
    await Promise.all(ranges.slice(i, i + CONCURRENCY).map(([f, t]) => scanRange(f, t)));
  }

  const ops: QueueOp[] = [];
  for (const [id, calls] of scheduled) {
    if (done.has(id)) continue;
    const [readyAt, ready] = await Promise.all([
      client.readContract({ address: addresses.timelock, abi: TIMELOCK_READ_ABI, functionName: "getTimestamp", args: [id as Hex] }),
      client.readContract({ address: addresses.timelock, abi: TIMELOCK_READ_ABI, functionName: "isOperationReady", args: [id as Hex] }),
    ]);
    if (readyAt === 0n) continue;
    ops.push({
      id,
      calls: [...calls.entries()].sort((a, b) => a[0] - b[0]).map(([, c]) => c),
      readyAt: readyAt.toString(),
      ready,
    });
  }
  ops.sort((a, b) => Number(BigInt(a.readyAt) - BigInt(b.readyAt)));

  return { ops, scannedToBlock: latest.toString() };
}

export async function GET() {
  try {
    if (cache && Date.now() - cache.at < CACHE_TTL_MS) {
      return NextResponse.json(cache.payload, { headers: { "Cache-Control": "s-maxage=300" } });
    }
    inflight ??= scanQueue().finally(() => {
      inflight = undefined;
    });
    const payload = await inflight;
    cache = { at: Date.now(), payload };
    return NextResponse.json(payload, { headers: { "Cache-Control": "s-maxage=300" } });
  } catch {
    return NextResponse.json({ ops: [], scannedToBlock: "0", error: true }, { status: 200 });
  }
}
