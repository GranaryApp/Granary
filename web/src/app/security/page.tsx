import type { ReactNode } from "react";
import { PageHeader } from "@/components/PageHeader";

function H2({ children }: { children: ReactNode }) {
  return <h2 className="mt-10 border-t border-line pt-8 font-display text-xl font-semibold text-fg">{children}</h2>;
}

function P({ children }: { children: ReactNode }) {
  return <p className="mt-3 text-[15px] leading-relaxed text-muted">{children}</p>;
}

export default function SecurityPage() {
  return (
    <div className="mx-auto max-w-3xl">
      <PageHeader section="Security" title="Security and Bug Bounty" mark="ledger">
        <p className="text-sm">Report a vulnerability, get a response within 72 hours.</p>
      </PageHeader>

      <H2>Reporting a vulnerability</H2>
      <P>
        Email{" "}
        <a href="mailto:security@usegranary.app" className="underline underline-offset-4 hover:text-fg">
          security@usegranary.app
        </a>{" "}
        with a description of the issue and its impact, the affected contract address (or the page URL for website
        issues), and steps to reproduce, ideally with a proof of concept on a fork or test setup. Please do not
        disclose the issue publicly before we have had a chance to respond and fix it.
      </P>

      <H2>Response time</H2>
      <P>
        We acknowledge every report within 72 hours and share a first assessment, and where relevant a fix plan,
        within 7 days. We keep the reporter updated until the issue is resolved.
      </P>

      <H2>Scope</H2>
      <P>
        In scope: all Granary contracts on Robinhood Chain mainnet (4663), listed with verified source in the
        documentation, and this web app, for issues that could affect users or the transactions the app asks them
        to sign.
      </P>
      <P>
        Out of scope: third-party protocols Granary builds on (Morpho, LayerBank, Uniswap), which should be
        reported to their own teams; the deactivated V1 deployment, except for issues that could move funds still
        held there; social engineering and denial-of-service against public RPC infrastructure; and issues that
        require a compromised user wallet or private key.
      </P>

      <H2>Safe harbor</H2>
      <P>
        Security research done in good faith under this policy is welcome, and we will not pursue legal action
        against researchers who follow it: test only with your own wallets and your own funds, do not access or
        move other users&apos; funds or data, stop testing and report as soon as you have confirmed an issue, and
        do not disclose publicly until the issue is fixed or 90 days have passed since your report, whichever
        comes first.
      </P>

      <H2>Rewards</H2>
      <P>
        Valid reports are rewarded based on severity and impact, assessed case by case and paid in ETH or USDG on
        Robinhood Chain. Issues that could lead to loss of user funds, bypass the deployment caps, or break the
        exit paths (deposit, withdraw, recall, unbundle) are treated as the highest severity.
      </P>

      <H2>Current status</H2>
      <P>
        A Slither scan of the contracts reports no High-severity findings, and the contract test suite covers
        unit, fuzz, invariant, and fork tests. The full policy, including the contract list, is also published in
        the public repository.
      </P>
    </div>
  );
}
