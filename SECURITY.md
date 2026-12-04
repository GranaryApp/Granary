# Security Policy

## Reporting a vulnerability

Email **security@usegranary.app** with:

- a description of the issue and its impact,
- the affected contract address (or the page URL for website issues),
- steps to reproduce, ideally with a proof of concept on a fork or test setup.

Please do not disclose the issue publicly before we have had a chance to
respond and fix it.

## Response time

- We acknowledge every report within **72 hours**.
- We share a first assessment and, where relevant, a fix plan within
  **7 days**.
- We keep the reporter updated until the issue is resolved.

## Scope

In scope:

- All contracts listed in the README under "Deployed contracts", on
  Robinhood Chain mainnet (4663).
- The web app at https://www.usegranary.app, for issues that could affect
  users or the transactions the app asks them to sign.

Out of scope:

- Third-party protocols Granary builds on (Morpho, LayerBank, Uniswap).
  Please report those issues to the respective teams.
- The deactivated V1 deployment, except for issues that could move funds
  still held there.
- Social engineering, phishing of individual users, and denial-of-service
  against public RPC infrastructure.
- Issues that require a compromised user wallet or private key.

## Safe harbor

Security research done in good faith under this policy is welcome. If you
follow the rules below, we will not pursue legal action against you for
your research:

- Test only with your own wallets and your own funds.
- Do not access, move, or destroy other users' funds or data.
- Stop testing and report as soon as you have confirmed an issue.
- Do not disclose the issue publicly until it is fixed or 90 days have
  passed since your report, whichever comes first.

## Bug bounty: Phase 0 (recognition only)

The bounty program is currently in **Phase 0: recognition only, no payout**.
There is no funded reward pool yet, and this page will not pretend otherwise.
**Bounty Safe: not deployed yet. Funded: $0.** No money has been set aside;
the Safe address and the funding transaction will be published here before any
payout is promised.

- Valid reports in scope receive public credit in this repository (hall of
  fame) with the reporter's consent.
- **Retroactive payout commitment:** once the bounty fund reaches the
  **$15,000** cap, valid reports submitted during Phase 0 will be paid
  retroactively at the severity rates below. Reports are timestamped on
  receipt so the order and eligibility are not in dispute.
- **Severity rates (when funded):** Critical **$10,000**, High **$3,000**,
  Medium **$750**, Low **$200**.
- **Payout caps:** total payouts are capped at **$15,000 per year**, and
  while TVL is below $100,000 total payouts are additionally capped at
  **10% of TVL**.
- **Review date: 2027-03-04.** On or before this date the program status
  (funded, extended, or closed) will be updated here. Phase 0 is not an
  open-ended promise.

## Audit status

**Audit pending, target Q2 2027.** Trigger: as soon as TVL passes $25,000
or before deposits are opened to the public, whichever comes first. Until
then, deposits are not opened to the general public; the contracts run for
the team and for users who read the code themselves. The engagement scope
is documented in `AUDIT-SCOPE.md` on the `next-version` branch.

## Status

- A Slither scan of the contracts reports no High-severity findings (see
  `reports/slither.md`).
- The contract test suite covers unit, fuzz, invariant, and fork tests.
