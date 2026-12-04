import { NextResponse } from "next/server";

/**
 * Independent token security scans via the GoPlus Security API (chain 4663).
 * Read-only proxy: the browser never calls GoPlus directly, and results are
 * cached so the free API tier is not hammered. Scan data is GoPlus's own
 * analysis, shown as facts, not as a Granary verdict.
 */

export const maxDuration = 30;

const CHAIN_ID = "4663";
const MAX_TOKENS = 10;
const CACHE_TTL_MS = 600_000;

export type TokenScanJson = {
  address: string;
  name?: string;
  symbol?: string;
  isHoneypot?: string;
  buyTax?: string;
  sellTax?: string;
  isMintable?: string;
  isProxy?: string;
  canTakeBackOwnership?: string;
  ownerChangeBalance?: string;
  hiddenOwner?: string;
  selfdestruct?: string;
  transferPausable?: string;
  cannotBuy?: string;
  cannotSellAll?: string;
  isOpenSource?: string;
  holderCount?: string;
};

type ScanPayload = { scans: Record<string, TokenScanJson> };

const cache = new Map<string, { at: number; payload: ScanPayload }>();
const inflight = new Map<string, Promise<ScanPayload>>();

const ADDRESS_RE = /^0x[0-9a-fA-F]{40}$/;

function pick(raw: Record<string, unknown>, key: string): string | undefined {
  const value = raw[key];
  return value === null || value === undefined ? undefined : String(value);
}

async function fetchScan(address: string): Promise<TokenScanJson | undefined> {
  const res = await fetch(
    `https://api.gopluslabs.io/api/v1/token_security/${CHAIN_ID}?contract_addresses=${address}`,
    { headers: { accept: "application/json" }, signal: AbortSignal.timeout(15_000) },
  );
  if (!res.ok) return undefined;
  const body = (await res.json()) as { code?: number; result?: Record<string, Record<string, unknown>> };
  if (body.code !== 1 || !body.result) return undefined;
  const raw = body.result[address] ?? Object.values(body.result)[0];
  if (!raw) return undefined;
  return {
    address,
    name: pick(raw, "token_name"),
    symbol: pick(raw, "token_symbol"),
    isHoneypot: pick(raw, "is_honeypot"),
    buyTax: pick(raw, "buy_tax"),
    sellTax: pick(raw, "sell_tax"),
    isMintable: pick(raw, "is_mintable"),
    isProxy: pick(raw, "is_proxy"),
    canTakeBackOwnership: pick(raw, "can_take_back_ownership"),
    ownerChangeBalance: pick(raw, "owner_change_balance"),
    hiddenOwner: pick(raw, "hidden_owner"),
    selfdestruct: pick(raw, "selfdestruct"),
    transferPausable: pick(raw, "transfer_pausable"),
    cannotBuy: pick(raw, "cannot_buy"),
    cannotSellAll: pick(raw, "cannot_sell_all"),
    isOpenSource: pick(raw, "is_open_source"),
    holderCount: pick(raw, "holder_count"),
  };
}

async function loadScans(addresses: string[]): Promise<ScanPayload> {
  const entries = await Promise.all(
    addresses.map(async (address) => {
      try {
        return [address, await fetchScan(address)] as const;
      } catch {
        return [address, undefined] as const;
      }
    }),
  );
  const scans: Record<string, TokenScanJson> = {};
  for (const [address, scan] of entries) {
    if (scan) scans[address] = scan;
  }
  return { scans };
}

export async function GET(request: Request) {
  const param = new URL(request.url).searchParams.get("tokens") ?? "";
  const addresses = [...new Set(param.split(",").map((a) => a.trim().toLowerCase()).filter(Boolean))]
    .filter((a) => ADDRESS_RE.test(a))
    .slice(0, MAX_TOKENS);
  if (addresses.length === 0) {
    return NextResponse.json({ scans: {} }, { headers: { "Cache-Control": "public, s-maxage=60" } });
  }

  const key = addresses.slice().sort().join(",");
  try {
    const hit = cache.get(key);
    if (!hit || Date.now() - hit.at > CACHE_TTL_MS) {
      let pending = inflight.get(key);
      if (!pending) {
        pending = loadScans(addresses)
          .then((payload) => {
            cache.set(key, { at: Date.now(), payload });
            return payload;
          })
          .finally(() => inflight.delete(key));
        inflight.set(key, pending);
      }
      await pending;
    }
    return NextResponse.json(cache.get(key)!.payload, {
      headers: { "Cache-Control": "public, s-maxage=600, stale-while-revalidate=1200" },
    });
  } catch {
    return NextResponse.json({ error: "token scan unavailable" }, { status: 502 });
  }
}
