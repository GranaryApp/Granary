# Granary next-version migration plan (DRAFT, not executed)

Prepared 2026-12-04. Nothing in this plan has been broadcast. Every
transaction below needs its own preview and explicit confirmation before
signing.

## Why a new factory

`GranaryFactory.siloImplementation` is immutable, and every Silo is a clone
of it. The 2026-12-04 hardening fixes (CEI ordering in `_recall`,
return-value cross-check, per-strategy full exit with skip-on-fail) live in
`Silo.sol`, so they can only ship inside a new implementation behind a new
factory. Existing Silos keep the current code forever; they are never
upgraded in place.

## What changes, what does not

New deployments (2 contracts):

1. `Silo` implementation (hardened source, this tree).
2. `GranaryFactory` with `initialOwner = GranaryTimelock`
   (0xd6a29EFCEc8f30F40153E95ca90FCeBF892818a5) from block one, so no
   ownership transfer step is needed this time. Executor and guardian set
   in the constructor to the current bot (0xF42dC3232a4299A08e82E05A739CA7e54bf5fd61)
   and the Safe (0xf128e7c11ac38a718b5f404803ae0f937824bc4d).

Reused as-is (no redeploy):

- YieldReserve 0xfd6Ca76A67C9cC3924a1e157b24fcB70AC0aa73d (already owned by
  the timelock; the new factory points at it via `setYieldReserve`).
- LendingStrategy, AaveLendingStrategy, LiquidityStrategy (no functional
  change in the hardening batch; strategies verify the calling Silo through
  the Silo's own factory, so they work for Silos of either factory once
  approved).
- TwapOracle, SheafFactory, SheafBasket implementation, GDUO index
  (indexes are independent of the vault factory).
- GranaryTimelock, Safe guardian, executor bot wallet.

## Transaction list (each previewed separately)

Deployment (deployer: Granary Tech):

1. Deploy Silo implementation.
2. Deploy GranaryFactory(initialOwner=Timelock, impl, WETH, USDG,
   executor bot, Safe guardian).
3. Verify both on Sourcify (exact match) before any configuration.

Configuration (owner = timelock, so each is a scheduled operation with the
48-hour delay; batch them into one scheduleBatch where possible):

4. `setYieldReserve(existing reserve)`.
5. `setStrategyApproval` for profiles 0-5: LendingStrategy and
   AaveLendingStrategy with the current max weights (500/800/1100/1400/
   1700/2000 bps). LiquidityStrategy stays unapproved, matching today.
6. `setCaps` if non-zero caps are wanted (constructor comment: zero means
   no cap and must be replaced before public use; today the live factory
   runs with the values set at its launch, mirror those).

Cutover (web + ops, no chain transactions):

7. Web: point NEXT_PUBLIC_GRANARY_FACTORY at the new factory, redeploy,
   verify on usegranary.app (create-vault flow reads the new factory;
   portfolio still lists old-factory vaults for withdrawal).
8. Executor cron: point at the new factory; keep reading the old factory
   for recalls on legacy vaults until they are empty.
9. Old factory: schedule `setDepositsPaused(true)` through the timelock so
   no new deposits land in legacy Silos. Withdrawals and recalls on the
   old factory are never pausable and stay open permanently.

Migration of existing vaults (owner actions, no protocol transaction):

10. Each vault owner recalls and withdraws from the old Silo, then creates
    a new Silo on the new factory and re-deposits. At plan time the funded
    vaults are all Granary Tech's own (ETH 0.015, USDG 10.000207, USDG 10
    with 2 deployed to Morpho), so migration is three owner operations.

## Verification checklist before announcing

- Sourcify exact match for both new contracts.
- Full test suite green on the exact deployed source (143+ tests).
- One real end-to-end pass on the new factory with a small deposit:
  create, deposit, deploy, recall, withdraw, for both ETH and USDG.
- Web live checks: About page owner reads Timelock, new vault creation
  works, legacy vaults still withdrawable.
- GitHub: push the hardened source + new deployment record, update docs
  addresses and owner statements in the same batch.

## Rollback

Until step 7 (web cutover), nothing user-facing changes: the new factory
can be abandoned at zero cost. After cutover, rollback is pointing the web
and executor back at the old factory; legacy Silos are unaffected either
way because withdrawals never depend on the web app.

## Deferred to the following version (febri, 2026-12-04)

Config-setter hardening for `GranaryFactory.setStrategyApproval`. The 20%
hard cap is already enforced at deploy time in `Silo.deploy`
(`ExceedsCap`), so these are belt-and-suspenders, not cap fixes:

1. Validate the sum of a profile's strategy weights never exceeds
   `DEPLOY_CAP_BPS` (2000) when the setter is called.
2. Reject `maxWeightBps == 0` for an approved strategy (an approved but
   unusable strategy is a silent config bug).
3. Add an invariant test asserting the sum of weights per profile never
   exceeds the cap after any sequence of setter calls (not only the
   deploy-time fuzz test).
