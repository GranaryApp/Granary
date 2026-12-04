import type { ReactNode } from "react";
import { PageHeader } from "@/components/PageHeader";

function H2({ children }: { children: ReactNode }) {
  return <h2 className="mt-10 border-t border-line pt-8 font-display text-xl font-semibold text-fg">{children}</h2>;
}

function P({ children }: { children: ReactNode }) {
  return <p className="mt-3 text-[15px] leading-relaxed text-muted">{children}</p>;
}

export default function PrivacyPage() {
  return (
    <div className="mx-auto max-w-3xl">
      <PageHeader section="Legal" title="Privacy Policy" mark="ledger">
        <p className="text-sm">Last updated: December 2, 2026</p>
      </PageHeader>

      <H2>The short version</H2>
      <P>
        Granary has no accounts, no sign-up, and no tracking. We do not collect your name, email address, or any
        personal profile, and we do not sell or share personal data, because we do not collect it in the first place.
      </P>

      <H2>What happens on chain</H2>
      <P>
        Granary runs on a public blockchain. Your wallet address, your Vault, your deposits, withdrawals, and Index
        holdings are public by design and visible to anyone through a block explorer. That is how public blockchains
        work; Granary cannot make on-chain activity private. If you need privacy, use a fresh wallet address that is
        not linked to your identity.
      </P>

      <H2>What the website stores in your browser</H2>
      <P>
        The website uses your browser&apos;s local storage for functional settings only: your light/dark theme
        choice and your wallet connection session (managed by the wallet libraries). This data stays on your device
        and is not sent to Granary. Clearing your browser storage removes it.
      </P>

      <H2>Third-party services</H2>
      <P>
        To read chain data and connect wallets, the website talks to third-party infrastructure: Robinhood Chain RPC
        endpoints, WalletConnect (Reown) for QR-code wallet connections, and the Vercel hosting platform that serves
        this site. Those providers may process technical data such as IP addresses and request metadata under their
        own privacy policies. Granary does not run analytics, advertising trackers, or fingerprinting on this
        website.
      </P>

      <H2>Email</H2>
      <P>
        If you email us at support@usegranary.app, we receive your email address and whatever you write. We use it only
        to reply to you. We do not add you to mailing lists.
      </P>

      <H2>Changes</H2>
      <P>
        If this policy changes, the updated version will be published on this page with a new date. Questions:{" "}
        <a href="mailto:support@usegranary.app" className="underline underline-offset-4 hover:text-fg">
          support@usegranary.app
        </a>
        .
      </P>
    </div>
  );
}
