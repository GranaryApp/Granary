# Granary audit scope (engagement document)

Prepared 2026-12-04. This document defines the scope for a third-party
security audit engagement.

**Audit pending, target Q1 2027.** Trigger: as soon as TVL passes $50,000
or before deposits are opened to the public, whichever comes first. Until
the audit is complete, deposits are not opened to the general public; the
next-version contracts run for the team and for users who read the code
themselves. The engagement contract must be signed when the trigger hits;
the report itself may follow.

## Code under audit

- Repository: https://github.com/GranaryApp/Granary
- Branch: `next-version`
- Commit: 4b3013d3e61943ce4fa23661f0e23ac0816d3686
- The branch is the exact code intended for deployment. `main` is the
  currently deployed version and is out of scope except as a diff base.

## Scope

12 Solidity files, ~3,027 lines including comments (src/):

- GranaryFactory.sol: factory, profiles, caps, strategy approvals, pause.
- Silo.sol: per-user vault clone; deposit, deploy, recall, withdraw, loss
  accounting (LossRealized / LossProvisional).
- YieldReserve.sol: bonus-yield reserve.
- strategies/LendingStrategy.sol, strategies/AaveLendingStrategy.sol
  (LayerBank Aave V3 fork), strategies/LiquidityStrategy.sol (Uniswap V3),
  strategies/IStrategy.sol.
- sheaf/SheafFactory.sol, sheaf/SheafBasket.sol: index bundle/unbundle.
- oracles/TwapOracle.sol.
- governance/GranaryTimelock.sol.
- interfaces/Interfaces.sol.

Chain: Robinhood Chain (4663). Assets: WETH, USDG, tokenized stocks
(AAPL, NVDA) via the index contracts.

## Priority review areas

1. Loss accounting: LossRealized must never under-report a shortfall;
   provisional labeling must never alter booked amounts. An invariant suite
   (test/invariant/SiloLossInvariant.t.sol) states the intended properties;
   the auditor should attack the properties, not just the code.
2. Recall/exit paths: per-strategy full exit, skip-on-fail isolation,
   return-value cross-checks, CEI ordering, reentrancy surface.
3. Deployment caps and profile weights: no path may deploy above the
   per-strategy or total caps, including via losses or earnings folding.
4. Pause scope: guardian pause must block deposits/deploys only, never
   withdrawals or recalls.
5. Role separation: timelock owner, Safe guardian, executor bot bounds;
   what each role can and cannot do if compromised.
6. Oracle use: TWAP freshness/deviation handling on deposit vs exit paths.
7. Index bundle/unbundle: fee bounds, failure isolation per constituent,
   non-standard ERC20 returndata handling.
8. Volume cap in LiquidityStrategy: unit normalization (USDG value) and
   price-manipulation resistance.

## Known issues (accepted, documented)

KNOWN-ISSUES.md in this tree documents two Slither `reentrancy-balance`
findings on Silo._recall accepted as false positives, with justification
and invalidation conditions. The auditor is asked to confirm or refute
that assessment explicitly.

## Existing analysis provided to the auditor

- reports/slither-next-version.md (Slither run, 0 High after suppression)
- reports/manual-review-next-version.md (internal manual review)
- Full Foundry suite: 166 tests, including invariant and fuzz suites.

## Deliverables expected

- Written report with severity-rated findings, published in the repository
  after remediation.
- Fix-verification pass on remediation commits.
- Explicit statement on the two accepted Slither findings.

## Out of scope

- Morpho, LayerBank, Uniswap V3, and tokenized-stock issuer contracts
  (integration assumptions only).
- The web application (usegranary.app) and executor bot operations.
- The currently deployed version on `main`, except where the diff matters.
