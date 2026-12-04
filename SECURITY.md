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

## Rewards

Valid reports are rewarded based on severity and impact, assessed case by
case and paid in ETH or USDG on Robinhood Chain. Issues that could lead to
loss of user funds, bypass the deployment caps, or break the exit paths
(deposit, withdraw, recall, unbundle) are treated as the highest severity.

## Status

- A Slither scan of the contracts reports no High-severity findings (see
  `reports/slither.md`).
- The contract test suite covers unit, fuzz, invariant, and fork tests.
