import type { Metadata } from "next";

import { AddressLink } from "@/components/Common";
import { PageHeader } from "@/components/PageHeader";
import { addresses, externalAddresses } from "@/lib/config";

export const metadata: Metadata = {
  title: "Docs",
  description:
    "How Granary vaults, strategies, and indexes work on Robinhood Chain: the 20% rule, profiles, yield, fees, contracts, and security model.",
};

const AAVE_STRATEGY = externalAddresses.aaveStrategy;
const SILO_IMPL = externalAddresses.siloImpl;
const SHEAF_IMPL = externalAddresses.sheafImpl;
const SAFE = externalAddresses.protocolSafe;
const GDUO = externalAddresses.gduo;
const MORPHO_VAULT = externalAddresses.morphoVault;
const LAYERBANK_POOL = externalAddresses.layerBankPool;

const SECTIONS = [
  { id: "how-it-works", label: "How it works" },
  { id: "vaults", label: "Vaults & profiles" },
  { id: "strategies", label: "Strategies" },
  { id: "indexes", label: "Indexes" },
  { id: "yield-fees", label: "Yield & fees" },
  { id: "contracts", label: "Contracts" },
  { id: "security", label: "Security" },
  { id: "faq", label: "FAQ" },
] as const;

const CONTRACTS = [
  { name: "GranaryFactory", address: addresses.factory, blurb: "Creates vaults; holds profiles, strategy approvals, and caps. Holds no user funds." },
  { name: "SiloImpl", address: SILO_IMPL, blurb: "Vault implementation. Each vault is a clone owned by its creator." },
  { name: "YieldReserve", address: addresses.yieldReserve, blurb: "Pre-funded bonus-yield reserve. Bonuses are paid only from tokens already held here." },
  { name: "TwapOracle", address: addresses.twapOracle, blurb: "Time-weighted price checks used by the liquidity strategy." },
  { name: "LendingStrategy", address: addresses.lendingStrategy, blurb: "USDG lending via the Morpho Steakhouse vault (ERC-4626)." },
  { name: "AaveLendingStrategy", address: AAVE_STRATEGY, blurb: "WETH lending via LayerBank (Aave V3)." },
  { name: "LiquidityStrategy", address: addresses.liquidityStrategy, blurb: "USDG liquidity on Uniswap V3 with TWAP and slippage guardrails." },
  { name: "SheafFactory", address: addresses.sheafFactory, blurb: "Creates fully backed stock-token indexes." },
  { name: "SheafBasketImpl", address: SHEAF_IMPL, blurb: "Index implementation. Each index is a clone." },
  { name: "GDUO Index", address: GDUO, blurb: "Live index token: a fixed basket of 50% AAPL and 50% NVDA stock tokens, fully backed by the tokens held in the index contract." },
  { name: "GranaryTimelock", address: addresses.timelock, blurb: "Timelock for sensitive protocol changes. The ownership transfer was executed on 2026-12-04: this timelock now owns the factory, the YieldReserve, and the SheafFactory, so every admin change waits 48 hours (172,800 seconds) between scheduling and execution." },
  { name: "Protocol Safe", address: SAFE, blurb: "Protocol multisig. The live factory owner is read from the chain on the About page, so check it there before you rely on any setting." },
] as const;

const FAQ = [
  {
    q: "Is my deposit locked?",
    a: "No. Withdraw free funds at any time and recall deployed funds whenever you want. There are no lockups or queues.",
  },
  {
    q: "How much of my deposit is put to work?",
    a: "At most 20% of your principal, enforced by the contracts. The rest stays idle in your vault.",
  },
  {
    q: "Can the Granary team take my funds?",
    a: "No. There is no admin withdrawal function. The factory owner can change strategy approvals and caps; the executor can move funds only between your vault and approved strategies. Neither can send your funds to a wallet.",
  },
  {
    q: "What yield will I earn?",
    a: "Whatever the underlying markets pay: lending rates on Morpho and LayerBank, and trading fees on Uniswap. Granary does not promise an APY. Earnings are added to your principal when funds are recalled.",
  },
  {
    q: "Why did my withdrawal revert?",
    a: "Probably the 20% rule: the withdrawal would have left more than 20% of your remaining principal deployed. Recall some deployed funds first, then withdraw.",
  },
  {
    q: "What assets can I deposit?",
    a: "ETH (deposited natively and wrapped inside the vault) and USDG.",
  },
  {
    q: "What are the fees?",
    a: "No deposit, withdrawal, or performance fees on vaults. Index bundling may carry a small fee shown before you confirm (the live index charges 0.30%). You pay network gas for your own transactions.",
  },
  {
    q: "How are the contracts verified?",
    a: "Every contract is verified on Sourcify with an exact match, so anyone can read the code that is deployed. The full test suite and deployment records are public on GitHub.",
  },
] as const;

function H2({ id, children, first = false }: { id: string; children: React.ReactNode; first?: boolean }) {
  return (
    <h2
      id={id}
      className={`scroll-mt-24 font-display text-2xl font-semibold ${first ? "" : "mt-12 border-t border-line pt-10"}`}
    >
      {children}
    </h2>
  );
}

function P({ children }: { children: React.ReactNode }) {
  return <p className="mt-3 text-[15px] leading-relaxed text-muted">{children}</p>;
}

export default function DocsPage() {
  return (
    <div className="mx-auto max-w-5xl">
      <PageHeader section="Learn" title="Documentation" mark="ledger">
        Granary is a vault protocol on Robinhood Chain. You deposit ETH or USDG into your own vault, pick a
        profile, and Granary puts a capped slice of your deposit to work in approved yield strategies. Your principal
        stays yours: you can withdraw at any time, and no one (not the team, not the protocol owner, not the
        automation) can move your funds anywhere except back to you.
      </PageHeader>

      <div className="mt-8 lg:grid lg:grid-cols-[11rem_1fr] lg:gap-14">
        <nav aria-label="Docs sections" className="lg:sticky lg:top-24 lg:self-start">
          <p className="hidden text-xs text-muted lg:block">On this page</p>
          <ol className="flex flex-wrap gap-2 lg:mt-3 lg:block lg:space-y-1 lg:border-l lg:border-line">
            {SECTIONS.map((s, i) => (
              <li key={s.id}>
                <a
                  href={`#${s.id}`}
                  className="flex gap-2 rounded-md border border-line px-3 py-1.5 text-sm text-muted transition hover:text-fg lg:-ml-px lg:rounded-none lg:border-0 lg:border-l lg:border-transparent lg:py-1 lg:pl-4 lg:hover:border-barn dark:lg:hover:border-wheat"
                >
                  <span className="hidden font-mono text-xs leading-5 lg:inline">{String(i + 1).padStart(2, "0")}</span>
                  {s.label}
                </a>
              </li>
            ))}
          </ol>
        </nav>

        <article className="max-w-3xl">
      <H2 id="how-it-works" first>How it works</H2>
      <P>
        A vault is a personal smart contract that holds your deposit. It is not pooled with other users&apos; funds,
        and only your wallet can withdraw from it.
      </P>
      <P>
        <strong className="text-fg">The 20% rule.</strong> Granary never deploys more than 20% of your vault&apos;s
        principal into strategies. The other 80%+ stays idle in your vault, untouched. This cap is enforced by the
        contracts themselves. It is not a policy the team can quietly change for your vault. When you withdraw, the
        contracts check that the withdrawal would not push the deployed share above 20% of your remaining principal;
        if it would, recall some deployed funds first.
      </P>
      <P>
        <strong className="text-fg">Automation.</strong> An automated executor watches vaults, deploys idle funds into
        approved strategies up to the caps, compounds earnings back into principal, and simulates every transaction
        before sending it. The executor can only move funds between your vault and approved strategies. It cannot
        withdraw to any wallet, cannot change your profile, and cannot touch the 80% that stays idle.
      </P>

      <H2 id="vaults">Vaults and profiles</H2>
      <P>
        To create a vault: connect your wallet, go to Create, pick an asset (ETH or USDG) and a profile
        (Saver, Steady, Balanced, Growth, Bold, or Max Yield) and confirm. You can create multiple vaults with
        different assets or profiles.
      </P>
      <P>
        Every profile is bound by the same hard rules: at most 20% of principal deployed in total, a maximum
        weight per strategy that rises with the profile (5% for Saver up to 20% for Max Yield), and only strategies
        approved for your profile can receive funds. The effective maximum per profile is the lower of 20% and the
        sum of its strategy weights: Saver caps at 10% deployed in total, Steady at 16%, and only Balanced and
        above can reach the full 20%. Max Yield can place that entire 20% in a single strategy, so one strategy
        failure there can lose the full deployed share. Profiles set how the 20% may be spread across strategies; they do not change the 20% total. The per-strategy weights themselves are set through the timelock (48-hour public delay) and can be changed: the spread is a current setting, not a guarantee, and the full 20% could be concentrated in a single strategy. Only the 20% total is fixed in code. Approvals
        are visible on-chain. Deposit at any time (minimums apply: 0.005 ETH or 10 USDG); withdraw free funds at any time. There are no lockups
        and no withdrawal queues.
      </P>

      <H2 id="strategies">Strategies</H2>
      <P>
        <strong className="text-fg">LendingStrategy (USDG)</strong> supplies USDG to the Morpho Steakhouse USDG vault
        (<AddressLink address={MORPHO_VAULT} />) and earns lending yield, tracked per vault by share balance.
      </P>
      <P>
        <strong className="text-fg">AaveLendingStrategy: WETH lending via LayerBank (Aave V3 fork)</strong> supplies WETH to the LayerBank lending market
        (<AddressLink address={LAYERBANK_POOL} />, Aave V3 style) and earns supply yield, tracked per vault in scaled
        aToken units.
      </P>
      <P>
        <strong className="text-fg">LiquidityStrategy (USDG)</strong> provides Uniswap V3 liquidity within guardrails:
        full-range positions, a TWAP deviation check before minting, slippage limits, and a volume cap.
      </P>
      <P>
        <strong className="text-fg">Live rates:</strong> current lending rates are shown on the homepage and read
        from the chain: Morpho USDG lending as a 7-day trailing APY from share-price growth, and the LayerBank WETH
        supply rate. Uniswap liquidity earns trading fees, which depend on pool volume; full-range positions earn a
        share of those fees, minus any loss from price moves. Rates change with market demand and are never
        guaranteed.
      </P>
      <P>
        Strategies only accept calls from vaults registered with the factory, acting for themselves, and can only
        return funds to the vault that deposited them. Approvals a strategy grants are exact-amount and reset to zero
        after use. Earnings compound into your principal: anything returned above the amount deployed is added to
        your principal on recall.
      </P>

      <H2 id="indexes">Indexes</H2>
      <P>
        An index is a tokenized basket of Robinhood Chain stock tokens (AAPL, TSLA, NVDA, SPY). One index token always
        represents the same fixed bundle of underlying tokens. Bundle the underlying tokens to mint index tokens;
        unbundle to get them back, in kind, at any time. Every index token is fully backed by the tokens held in the
        index contract: no rebalancing, no leverage, no counterparty. Bundling may carry a small fee in index units,
        shown before you confirm; the live index charges 0.30%.
      </P>

      <H2 id="yield-fees">Yield and fees</H2>
      <P>
        Yield comes from the strategies: lending rates on Morpho and LayerBank, and trading fees on Uniswap. Rates are
        set by those markets, not by Granary, and Granary does not promise any APY. Separately, the YieldReserve is a
        pre-funded bonus rail: when bonus yield is credited to your vault, you claim it and it is paid from the
        reserve, never minted, never taken from other users.
      </P>
      <P>
        Reserve funding rule: the reserve is funded in the same asset as the vault it backs (USDG vaults by
        USDG, ETH vaults by ETH). A loss in one asset is only covered by reserve funds in that same asset. The
        funding target is 10% of deployed principal, topped up before deposits are opened to the public. The
        live reserve balance per asset is on the About page.
      </P>
      <P>
        Vaults charge no deposit, withdrawal, or performance fees. You pay Robinhood Chain gas for your own
        transactions; executor transactions are paid by the protocol.
      </P>

      <H2 id="contracts">Contracts</H2>
      <P>All contracts are deployed on Robinhood Chain (4663) and verified on Sourcify (exact match).</P>
      <div className="mt-4 space-y-3">
        {CONTRACTS.map((c) => (
          <div key={c.name} className="rounded-xl border border-line p-4">
            <div className="flex flex-wrap items-baseline justify-between gap-2">
              <span className="font-display font-semibold">{c.name}</span>
              <AddressLink address={c.address} />
            </div>
            <p className="mt-1 text-sm text-muted">{c.blurb}</p>
          </div>
        ))}
      </div>

      <H2 id="security">Security model</H2>
      <P>
        The contracts guarantee: only your wallet can withdraw from your vault; at most 20% of principal deployed; a
        maximum weight per strategy; isolated per-vault positions inside strategies; registered-vault checks on every
        strategy call; exact-amount approvals reset to zero; and accounting measured by actual balance changes rather
        than trusted return values.
      </P>
      <P>
        The factory owner sets strategy approvals and caps but cannot move user funds. The current owner address is read live on the About page. The executor moves funds
        only between vaults and approved strategies, within the caps. The guardian can pause new deposits in an
        emergency; pausing never blocks withdrawals or recalls.
      </P>
      <P>
        Risk notes: strategy yield depends on external
        markets. If one has an incident, the deployed slice (at most 20% of your principal) is exposed to it. The
        20% cap bounds strategy risk; it does not eliminate it.
      </P>

      <H2 id="faq">FAQ</H2>
      <div className="card mt-4 divide-y divide-line">
        {FAQ.map((item) => (
          <details key={item.q} className="group px-5 py-4 [&_summary::-webkit-details-marker]:hidden">
            <summary className="flex cursor-pointer list-none items-center justify-between gap-4 font-display font-semibold">
              {item.q}
              <span
                aria-hidden="true"
                className="relative h-4 w-4 shrink-0 before:absolute before:left-0 before:top-1/2 before:h-[1.5px] before:w-4 before:-translate-y-1/2 before:bg-current after:absolute after:left-1/2 after:top-0 after:h-4 after:w-[1.5px] after:-translate-x-1/2 after:bg-current after:transition-transform group-open:after:scale-y-0"
              />
            </summary>
            <p className="mt-2 text-[15px] leading-relaxed text-muted">{item.a}</p>
          </details>
        ))}
      </div>
        </article>
      </div>
    </div>
  );
}
