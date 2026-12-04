import { PageHeader } from "@/components/PageHeader";

export default function SecurityPage() {
  return (
    <main className="mx-auto w-full max-w-3xl px-5 pb-24 pt-10 lg:px-8">
      <PageHeader section="Security" title="Security and Bug Bounty" mark="ledger">
        How to report a vulnerability, what is in scope, and where the bounty program honestly stands today.
      </PageHeader>

      <section className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Bug bounty: Phase 0 (recognition only)</h2>
        <p className="mt-3 text-sm leading-6 text-muted">
          The bounty program is currently in <strong className="text-fg">Phase 0: recognition only, no payout</strong>.
          There is no funded reward pool yet, and this page will not pretend otherwise. A bounty without money is a
          hall of fame, and it is labeled as one. <strong className="text-fg">Bounty Safe: not deployed yet.
          Funded: $0.</strong> No money has been set aside; the Safe address and the funding transaction will be
          published here before any payout is promised.
        </p>
        <ul className="mt-4 list-disc space-y-2 pl-5 text-sm leading-6 text-muted">
          <li>
            Valid reports in scope receive public credit in the Granary repository (hall of fame), with the
            reporter&apos;s consent.
          </li>
          <li>
            <strong className="text-fg">Retroactive payout commitment:</strong> once the bounty fund reaches the
            $15,000 cap, valid reports submitted during Phase 0 will be paid retroactively at the severity rates
            below. Reports are timestamped on receipt, so order and eligibility are not in dispute.
          </li>
          <li>
            <strong className="text-fg">Severity rates (when funded):</strong> Critical $10,000, High $3,000,
            Medium $750, Low $200.
          </li>
          <li>
            <strong className="text-fg">Payout caps:</strong> total payouts are capped at $15,000 per year, and
            while TVL is below $100,000 total payouts are additionally capped at 10% of TVL.
          </li>
          <li>
            <strong className="text-fg">Review date: 2027-03-04.</strong> On or before this date, the program
            status (funded, extended, or closed) will be updated here and in the repository. Phase 0 is not an
            open-ended promise.
          </li>
        </ul>
      </section>

      <section className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Reporting a vulnerability</h2>
        <p className="mt-3 text-sm leading-6 text-muted">
          Email <a className="underline underline-offset-4" href="mailto:security@usegranary.app">security@usegranary.app</a> with
          a description of the issue and its impact, the affected contract address (or page URL for website issues),
          and steps to reproduce, ideally with a proof of concept on a fork or test setup. Please do not disclose
          the issue publicly before we have had a chance to respond and fix it.
        </p>
        <ul className="mt-4 list-disc space-y-2 pl-5 text-sm leading-6 text-muted">
          <li>We acknowledge every report within 72 hours.</li>
          <li>We share a first assessment and, where relevant, a fix plan within 7 days.</li>
          <li>We keep the reporter updated until the issue is resolved.</li>
        </ul>
      </section>

      <section className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Scope</h2>
        <p className="mt-3 text-sm leading-6 text-muted">In scope:</p>
        <ul className="mt-2 list-disc space-y-2 pl-5 text-sm leading-6 text-muted">
          <li>All Granary contracts on Robinhood Chain mainnet (4663), including the strategies.</li>
          <li>This web app, for issues that could affect users or the transactions the app asks them to sign.</li>
        </ul>
        <p className="mt-4 text-sm leading-6 text-muted">Out of scope:</p>
        <ul className="mt-2 list-disc space-y-2 pl-5 text-sm leading-6 text-muted">
          <li>Third-party protocols Granary builds on (Morpho, LayerBank, Uniswap). Report those to their teams.</li>
          <li>The deactivated V1 deployment, except for issues that could move funds still held there.</li>
          <li>Social engineering, phishing of individual users, and denial-of-service against public RPC infrastructure.</li>
          <li>Issues that require a compromised user wallet or private key.</li>
        </ul>
      </section>

      <section className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Safe harbor</h2>
        <p className="mt-3 text-sm leading-6 text-muted">
          Security research done in good faith under this policy is welcome. If you test only with your own wallets
          and funds, do not access or move other users&apos; funds or data, stop and report as soon as you confirm
          an issue, and do not disclose publicly until it is fixed or 90 days have passed since your report, we will
          not pursue legal action against you for your research.
        </p>
      </section>

      <section className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Self-review findings (2026-12-04)</h2>
        <p className="mt-3 text-sm leading-6 text-muted">
          Issues we found in our own review pass, with the status of each one. Nothing here came from an outside
          report. Every number below is checkable against the contracts and the JSON endpoints on the About page.
        </p>
        <ul className="mt-4 list-disc space-y-2 pl-5 text-sm leading-6 text-muted">
          <li>
            <strong className="text-fg">Deposit caps were unlimited — fixed, executing Sunday.</strong> The
            factory caps read 0/0 (no limit). Caps of 1,000 USDG / 0.25 ETH global and 100 USDG / 0.05 ETH per
            vault are scheduled in the timelock and execute Sunday 7:09 AM UTC after the public 48-hour delay.
          </li>
          <li>
            <strong className="text-fg">Profile limits did not match our copy — fixed.</strong> Saver maxes at
            10% deployed and Steady at 16%, not the 20% the site implied, and Max Yield can place the full 20% in
            a single strategy. Profiles are now described as preference tiers with the real per-profile maximums
            shown across the site and docs.
          </li>
          <li>
            <strong className="text-fg">The weight setter does not validate the sum — fixed in next
            version.</strong> setStrategyApproval accepts weights without checking the sum stays at or below
            2,000 bps. The deploy-time cap protects funds, but a bad configuration can be saved. Setter validation
            plus an invariant test are recorded for the next contract version in the repository.
          </li>
          <li>
            <strong className="text-fg">The loss endpoint failed under load — fixed.</strong> /api/losses
            returned 502 when the RPC log scan hit its limits. Fixed with retries, chunked scanning, and a
            completeness flag so a partial scan is labeled as partial.
          </li>
          <li>
            <strong className="text-fg">Test coverage was thinner than it should be — fixed.</strong> Branch
            coverage on the next-version branch sat at 56.67%. It is now 98.10% (206/210) with 241 tests passing;
            the four remaining branches are documented as unreachable in the coverage report.
          </li>
          <li>
            <strong className="text-fg">The reserve is empty and the rule was unwritten — rule published,
            funding next.</strong> The YieldReserve holds 0 in both assets. The funding rule is published
            (same-asset funding, 10% of deployed principal target), and the balance stays stated as 0 until the
            first funding lands.
          </li>
        </ul>
      </section>

      <section className="mt-10">
        <h2 className="font-display text-2xl font-semibold">Audit status</h2>
        <p className="mt-3 text-sm leading-6 text-muted">
          <strong className="text-fg">Audit pending, target Q2 2027.</strong> Trigger: as soon as TVL passes
          $25,000 or before deposits are opened to the public, whichever comes first. Granary is live and deposits
          are open on-chain today; the audit is a readiness gate still being closed, and the deposit caps above
          keep exposure small until it is. The engagement scope is documented in the repository.
        </p>
      </section>
    </main>
  );
}
