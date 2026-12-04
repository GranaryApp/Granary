import Link from "next/link";
import type { ReactNode } from "react";
import { PageHeader } from "@/components/PageHeader";

function H2({ children }: { children: ReactNode }) {
  return <h2 className="mt-10 border-t border-line pt-8 font-display text-xl font-semibold text-fg">{children}</h2>;
}

function P({ children }: { children: ReactNode }) {
  return <p className="mt-3 text-[15px] leading-relaxed text-muted">{children}</p>;
}

export default function TermsPage() {
  return (
    <div className="mx-auto max-w-3xl">
      <PageHeader section="Legal" title="Terms of Use" mark="ledger">
        <p className="text-sm">Last updated: December 2, 2026</p>
      </PageHeader>

      <H2>1. What Granary is</H2>
      <P>
        Granary is non-custodial software: a website and a set of smart contracts on Robinhood Chain (chain ID
        4663). The contracts let you open an isolated Vault controlled by your own wallet, deposit ETH or USDG, and
        optionally have a capped share of that deposit placed into third-party yield strategies. Granary also offers
        fully backed stock-token Indexes that you can mint and redeem in kind.
      </P>
      <P>
        Granary never takes custody of your assets. No one at Granary can move funds out of your Vault to any address
        other than your own wallet. You interact with the contracts directly from your wallet, and every transaction
        you sign is final once confirmed on chain.
      </P>

      <H2>2. No financial advice, no guaranteed yield</H2>
      <P>
        Nothing on this website is financial, investment, tax, or legal advice. Yield comes from external markets
        (lending rates and trading fees) and is variable. Granary does not promise, target, or guarantee any APY,
        return, or profit. Any rates shown on this site are read from the chain at the time you view them and can
        change at any moment.
      </P>

      <H2>3. Risks you accept</H2>
      <P>
        By using Granary you accept, among others, these risks: smart-contract bugs; failures, exploits, or
        insolvency at third-party protocols your Vault may deploy into (for example Morpho, LayerBank, or Uniswap);
        market and liquidity risk, including losses on liquidity positions; oracle and price-feed risk; blockchain
        congestion, reorganization, or failure; and the risk of losing access to your own wallet. The contracts cap
        strategy deployment at 20% of your Vault principal, which bounds but does not eliminate strategy risk.
      </P>
      <P>
        Granary contracts are verified on Sourcify so anyone can read the exact deployed code, but they have not
        been formally audited by a third-party security firm. Read the code and the{" "}
        <Link href="/docs#security" className="underline underline-offset-4 hover:text-fg">
          security model
        </Link>{" "}
        before you deposit.
      </P>

      <H2>4. Your responsibilities</H2>
      <P>
        You are responsible for your wallet, your keys, and every transaction you sign. Verify contract addresses
        against the{" "}
        <Link href="/docs#contracts" className="underline underline-offset-4 hover:text-fg">
          contracts page
        </Link>{" "}
        before interacting. You are responsible for complying with the laws that apply to you, including tax
        obligations on any earnings. Do not use Granary for unlawful activity.
      </P>

      <H2>5. Protocol operation</H2>
      <P>
        Granary is operated with a multisig Safe and a 48-hour timelock for administrative changes; the current
        owner and live settings are shown on the{" "}
        <Link href="/about" className="underline underline-offset-4 hover:text-fg">
          About page
        </Link>
        . Deposits can be paused in an emergency; withdrawals from your Vault are not pausable by the protocol.
        Granary may change, pause, or discontinue the website or parts of the protocol at any time. Because the
        contracts are non-custodial, your Vault remains accessible to your wallet through the contracts even if this
        website is unavailable.
      </P>

      <H2>6. No warranty, limitation of liability</H2>
      <P>
        Granary is provided &quot;as is&quot; and &quot;as available&quot;, without warranties of any kind, express or
        implied. To the maximum extent permitted by law, Granary and its contributors are not liable for any loss of
        funds, profits, or data arising from your use of the website or contracts, including losses caused by
        third-party protocols, market movements, or your own transactions.
      </P>

      <H2>7. Third-party services</H2>
      <P>
        The website connects to third-party services such as wallet providers, RPC endpoints, and block explorers.
        Your use of those services is governed by their own terms. Granary is not responsible for their availability
        or accuracy.
      </P>

      <H2>8. Changes to these terms</H2>
      <P>
        These terms may be updated from time to time. The version published on this page applies from the date shown
        above. Continuing to use Granary after an update means you accept the updated terms.
      </P>

      <H2>9. Contact</H2>
      <P>
        Questions about these terms:{" "}
        <a href="mailto:support@usegranary.app" className="underline underline-offset-4 hover:text-fg">
          support@usegranary.app
        </a>
        .
      </P>
    </div>
  );
}
