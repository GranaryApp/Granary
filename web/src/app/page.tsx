"use client";

import Link from "next/link";

import { CopyButton, StatTile } from "@/components/Common";
import { useBasketAddresses } from "@/hooks/useBaskets";
import { useLiveRates } from "@/hooks/useLiveRates";
import { OwnershipNote, RealisticYieldNote } from "@/components/HomeNotes";
import { HeroScene, HorizonSketch, SeasonSketch } from "@/components/Sketches";
import { WheatField } from "@/components/WheatField";
import { useProtocolHealth } from "@/hooks/useProtocolHealth";
import { useProtocolStats } from "@/hooks/useSilos";
import { addresses, externalAddresses } from "@/lib/config";
import { formatAmount, formatBps, formatPct } from "@/lib/format";
import { MORPHO_FALLBACK_APY } from "@/lib/yield";

const STEPS = [
  {
    season: "Spring",
    title: "Store it",
    body: "Open a Vault that answers only to your wallet, then deposit ETH or USDG. Withdrawals go straight back to your wallet and are never paused.",
  },
  {
    season: "Summer",
    title: "Grow it",
    body: "A protocol executor can place a capped share of your Vault into approved strategies: USDG lending through a Morpho vault, WETH lending on LayerBank, and WETH/USDG liquidity on Uniswap V3. The cap is enforced on chain, and you can start a recall at any time.",
  },
  {
    season: "Autumn",
    title: "Harvest it",
    body: "Earnings from strategies are added to your principal when funds are recalled. Bonus yield, when funded by the protocol, is credited to your Vault and claimed on your own schedule: manual, weekly, or monthly. Yield is variable and is not guaranteed.",
  },
  {
    season: "Winter",
    title: "Make an Index",
    body: "Wrap allow-listed Robinhood Stock Tokens into a fully backed Index. Minting and redeeming are always in kind, so market prices never decide how many units you receive.",
  },
];

const PRINCIPLES = [
  "One isolated Vault per depositor",
  "Withdrawals are never paused",
  "Deployment cap enforced on chain",
  "Verified on Sourcify",
];

const EXPLORER = "https://robinhoodchain.blockscout.com/address/";
const SOURCIFY = "https://repo.sourcify.dev/4663/";

const INTEGRATIONS = [
  {
    name: "Morpho",
    role: "Lending",
    detail: "USDG supplied to a Morpho vault",
    rate: "morpho",
    address: externalAddresses.morphoVault,
  },
  {
    name: "LayerBank",
    role: "Lending",
    detail: "WETH supplied to a LayerBank market",
    rate: "layerbank",
    address: externalAddresses.layerBankPool,
  },
  {
    name: "Uniswap V3",
    role: "Liquidity",
    detail: "Full-range WETH/USDG position, 0.01% fee tier \u00b7 fees variable",
    rate: null,
    address: externalAddresses.uniswapPool,
  },
  {
    name: "Robinhood Chain",
    role: "Settlement",
    detail: "Every Vault, strategy and Index lives on chain 4663",
    rate: null,
    address: null,
  },
];

const SAFEGUARDS = [
  {
    title: "Your keys, your Vault",
    body: "Each depositor gets an isolated Vault clone. Only its owner can deposit, withdraw or claim, and withdrawals always go to the owner's wallet. If a strategy returns less than it received, the loss is written off so the rest of your principal stays withdrawable.",
  },
  {
    title: "Capped deployment",
    body: "The executor can only place a capped share of principal into approved strategies, and only in the Vault's own asset. It has no function that sends funds anywhere else.",
  },
  {
    title: "Price-guarded liquidity",
    body: "Liquidity deposits revert when the pool price is more than 100 ticks away from its 30-minute TWAP, and every swap carries a slippage limit.",
  },
  {
    title: "Open, verified code",
    body: "Every Granary contract in the table below, including the Vault implementation, is verified on Sourcify with an exact match, so anyone can read the deployed code.",
  },
];

const CONTRACTS = [
  ["GranaryFactory", addresses.factory],
  ["Silo (Vault implementation)", externalAddresses.siloImpl],
  ["LendingStrategy (Morpho)", addresses.lendingStrategy],
  ["AaveLendingStrategy (LayerBank)", externalAddresses.aaveStrategy],
  ["LiquidityStrategy", addresses.liquidityStrategy],
  ["YieldReserve", addresses.yieldReserve],
  ["TwapOracle", addresses.twapOracle],
  ["SheafFactory", addresses.sheafFactory],
  ["GDUO Index", externalAddresses.gduo],
  ["GranaryTimelock", addresses.timelock],
] as const;

const short = (a: string) => `${a.slice(0, 6)}…${a.slice(-4)}`;

export default function HomePage() {
  const stats = useProtocolStats();
  const baskets = useBasketAddresses();
  const rates = useLiveRates();
  const health = useProtocolHealth();
  const pending = stats.isError ? "—" : "…";

  const rateText = (rate: string | null) => {
    if (rate === null) return null;
    const apy = rate === "morpho" ? rates.morphoApy : rates.layerBankApy;
    const loading = rate === "morpho" ? rates.morphoLoading : rates.layerBankLoading;
    if (apy !== undefined) return `${(apy * 100).toFixed(2)}% APY`;
    if (loading) return "loading rate\u2026";
    // Morpho trailing APY needs historical state this RPC does not serve;
    // fall back to the last measured figure (2 Dec 2026, see Docs).
    return rate === "morpho" ? `~${formatPct(MORPHO_FALLBACK_APY, 1)} APY` : "variable rate";
  };

  return (
    <div>
      <section className="relative -mt-8 ml-[calc(50%-50vw)] w-screen overflow-hidden border-b border-line">
        <HeroScene className="pointer-events-none absolute bottom-6 right-0 h-[300px] w-full text-fg sm:h-[380px] lg:bottom-10 lg:right-[max(1rem,calc(50vw_-_36rem))] lg:h-[540px] lg:w-[58%]" />
        <WheatField className="pointer-events-none absolute inset-x-0 bottom-0 h-28 w-full sm:h-36 lg:h-44" />
        <div className="relative mx-auto max-w-6xl px-4 pb-[310px] pt-12 sm:pb-[380px] sm:pt-16 lg:min-h-[660px] lg:pb-48 lg:pt-20">
          <p className="text-sm text-muted">Built on Robinhood Chain</p>
          <h1 className="mt-4 max-w-xl font-display text-5xl font-semibold leading-[1.02] sm:text-6xl lg:text-7xl">
            Deposit. Earn. <span className="text-barn dark:text-wheat">Withdraw anytime.</span>
          </h1>
          <p className="mt-6 max-w-md text-lg text-muted">
            Granary is non-custodial yield and stock-index infrastructure for Robinhood Chain. Every depositor gets an
            isolated Vault controlled by their own wallet, and anyone can bundle Stock Tokens into fully backed
            Indexes.
          </p>
          <div className="mt-8 flex flex-wrap gap-3">
            <Link href="/create" className="btn-primary px-6 py-3 text-base">
              Open your Vault
            </Link>
            <Link href="/indexes" className="btn-secondary bg-bg/80 px-6 py-3 text-base">
              Explore Indexes
            </Link>
          </div>
          <div className="mt-6 flex max-w-full flex-col items-start gap-1.5 rounded-2xl border border-line bg-bg/80 px-4 py-3 sm:inline-flex sm:flex-row sm:flex-wrap sm:items-center sm:gap-x-3 sm:gap-y-2 sm:rounded-full sm:py-2">
            <span className="text-sm font-semibold">$GRANARY</span>
            <code className="break-all font-mono text-xs text-muted sm:text-sm">
              0x34e1d4edf769b46ba7ab222d5cbc4f1a8329bc67
            </code>
            <CopyButton value="0x34e1d4edf769b46ba7ab222d5cbc4f1a8329bc67" />
          </div>
        </div>
      </section>

      <ol className="grid border-b border-line text-sm sm:grid-cols-2 lg:grid-cols-4">
        {PRINCIPLES.map((p, index) => (
          <li key={p} className="flex gap-3 border-line py-4 sm:px-4 sm:first:pl-0 lg:border-l lg:first:border-l-0">
            <span className="font-mono text-muted">{index + 1}</span>
            {p}
          </li>
        ))}
      </ol>

      <div className="mt-12" />
      <section aria-label="Integrations" className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Where the money goes</h2>
        <div className="mt-4 grid border-y border-line sm:grid-cols-2 lg:grid-cols-4 lg:divide-x lg:divide-line">
          {INTEGRATIONS.map((i) => (
            <div key={i.name} className="flex flex-col border-b border-line py-5 last:border-b-0 sm:px-5 sm:first:pl-0 lg:border-b-0">
              <p className="text-xs text-muted">{i.role}</p>
              <p className="mt-1 font-display text-xl font-semibold">{i.name}</p>
              <p className="mt-1 text-sm text-muted">
                {i.detail}
                {i.rate !== null && <> · {rateText(i.rate)}</>}
              </p>
              {i.rate !== null && (
                <p className="mt-1 text-xs text-muted">
                  {i.rate === "morpho" ? "7-day trailing, read live from chain" : "Current supply rate, read live from chain"}
                </p>
              )}
              {i.address && (
                <a
                  href={EXPLORER + i.address}
                  target="_blank"
                  rel="noreferrer"
                  className="mt-3 font-mono text-xs text-barn underline-offset-4 hover:underline dark:text-wheat"
                >
                  {short(i.address)} ↗
                </a>
              )}
            </div>
          ))}
        </div>
        <RealisticYieldNote />
      </section>

      <section aria-label="Live protocol stats" className="mt-12">
        <div className="flex flex-wrap items-end justify-between gap-2">
          <h2 className="font-display text-2xl font-semibold">Protocol at a glance</h2>
          <p className="flex items-center gap-2 text-sm text-muted">
            <span aria-hidden="true" className="h-2 w-2 rounded-full bg-sage" />
            Read directly from Robinhood Chain
          </p>
        </div>
        <div className="mt-4 grid grid-cols-2 gap-3 lg:grid-cols-4">
          <StatTile
            label="Vaults created"
            value={stats.totalSilos !== undefined ? stats.totalSilos.toString() : pending}
            hint="Across all depositors"
          />
          <StatTile
            label="ETH stored"
            value={stats.totalPrincipalWeth !== undefined ? `${formatAmount(stats.totalPrincipalWeth, 18)} ETH` : pending}
            hint="Principal held in ETH Vaults"
          />
          <StatTile
            label="USDG stored"
            value={stats.totalPrincipalUsdg !== undefined ? `${formatAmount(stats.totalPrincipalUsdg, 6)} USDG` : pending}
            hint="Principal held in USDG Vaults"
          />
          <StatTile
            label="Indexes"
            value={baskets.isLoading ? "…" : baskets.error ? "—" : baskets.total.toString()}
            hint={
              stats.deployCapBps !== undefined
                ? `Vault deploy cap ${formatBps(stats.deployCapBps)} of principal`
                : "Fully backed, redeemable in kind"
            }
          />
        </div>
      </section>

      {stats.depositsPaused && (
        <p className="mt-4 rounded-xl border border-barn/50 bg-barn/10 px-4 py-3 text-sm" role="alert">
          New deposits and strategy deployments are paused by the guardian. Withdrawals, recalls and yield claims keep
          working as normal.
        </p>
      )}

      <section aria-label="How Granary works" className="mt-16">
        <h2 className="font-display text-3xl font-semibold sm:text-4xl">How Granary works</h2>
        <p className="mt-3 max-w-2xl text-muted">
          Four steps, each one a rule written into the contracts rather than a promise on a web page.
        </p>
        <ol className="mt-8 border-t border-line">
          {STEPS.map((step, index) => (
            <li key={step.title} className="grid grid-cols-[4.5rem_1fr] items-start gap-x-4 gap-y-2 border-b border-line py-6 sm:grid-cols-[5.5rem_12rem_1fr] sm:gap-6">
              <SeasonSketch index={index} className="row-span-2 h-[4.5rem] w-[4.5rem] text-fg sm:row-span-1 sm:h-[5.5rem] sm:w-[5.5rem]" />
              <div>
                <h3 className="font-display text-xl font-semibold">{step.title}</h3>
                <p className="text-sm text-muted">{step.season}</p>
              </div>
              <p className="col-start-2 max-w-2xl leading-relaxed text-muted sm:col-start-auto">{step.body}</p>
            </li>
          ))}
        </ol>
      </section>

      <section aria-label="Security" className="mt-16">
        <h2 className="font-display text-3xl font-semibold sm:text-4xl">Security you can check yourself</h2>
        <dl className="mt-8 grid gap-x-12 gap-y-8 sm:grid-cols-2">
          {SAFEGUARDS.map((g) => (
            <div key={g.title} className="border-l-2 border-barn/70 pl-5 dark:border-wheat/70">
              <dt className="font-display text-lg font-semibold">{g.title}</dt>
              <dd className="mt-2 text-sm leading-relaxed text-muted">{g.body}</dd>
            </div>
          ))}
        </dl>
        <div className="card mt-10 overflow-x-auto p-0">
          <table className="w-full text-left text-sm">
            <thead>
              <tr className="border-b border-line text-xs text-muted">
                <th className="px-5 py-3 font-medium">Contract</th>
                <th className="px-5 py-3 font-medium">Address</th>
                <th className="px-5 py-3 font-medium">Source</th>
              </tr>
            </thead>
            <tbody>
              {CONTRACTS.map(([name, address]) => (
                <tr key={name} className="border-b border-line/60 last:border-0">
                  <td className="whitespace-nowrap px-5 py-3 font-medium">{name}</td>
                  <td className="whitespace-nowrap px-5 py-3">
                    <a href={EXPLORER + address} target="_blank" rel="noreferrer" className="font-mono text-xs hover:underline">
                      <span className="hidden sm:inline">{address}</span>
                      <span className="sm:hidden">{short(address)}</span>
                    </a>
                  </td>
                  <td className="whitespace-nowrap px-5 py-3">
                    <a href={SOURCIFY + address} target="_blank" rel="noreferrer" className="text-xs text-barn hover:underline dark:text-wheat">
                      Sourcify ↗
                    </a>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <OwnershipNote />
      </section>

      <HorizonSketch className="mt-20 block h-40 w-full text-fg sm:h-52" />
      <section className="flex flex-col gap-6 border-t border-line pt-10 sm:flex-row sm:items-end sm:justify-between">
        <div>
        <h2 className="font-display text-3xl font-semibold sm:text-4xl">Your harvest, your keys.</h2>
        <p className="mt-3 max-w-xl text-muted">
          Open a Vault in one transaction. Only your wallet can deposit, withdraw or claim.
        </p>
        </div>
        <div className="flex flex-wrap gap-3">
          <Link href="/create" className="btn-primary px-6 py-3 text-base">
            Open your Vault
          </Link>
          <Link href="/about" className="btn-secondary px-6 py-3 text-base">
            Read how it works
          </Link>
        </div>
      </section>
    </div>
  );
}
