# Manual Review — Granary Silos Contracts (next version)

- Scope: `src/Silo.sol`, `src/GranaryFactory.sol`, `src/strategies/*.sol`, `src/sheaf/*.sol`, `src/YieldReserve.sol`, `src/oracles/TwapOracle.sol`
- Date: 2026-12-04
- Checklist: CEI ordering on every external call; unchecked return values; loops containing external calls (failure isolation); access control on every state-changing function; cap/weight enforcement paths; pause scope; oracle staleness/deviation handling; approval exactness
- Result: 0 Critical, 0 High, 0 Medium, 3 Low, 10 Info. Findings only; no source changes made.

## Findings

### L-1. LiquidityStrategy volume cap mixes units (USDG vs WETH wei)
- Location: `src/strategies/LiquidityStrategy.sol:265` (`_consumeVolume(amount)`, USDG units), `src/strategies/LiquidityStrategy.sol:387` (`_tryConsumeVolume(wethToSwap)`, WETH wei), `src/strategies/LiquidityStrategy.sol:598-606`
- Severity: Low
- Rationale: Deposits consume the per-window volume cap in USDG units (6 decimals) while exit swaps consume it in WETH wei (18 decimals) against the same `volumeCapPerWindow`. Depending on the configured cap, exit swaps can systematically fail the soft check (WETH proceeds stay as tracked leftover; safe but degraded) or the deposit cap is effectively unbounded. No fund-loss path; exit liveness of the WETH leg depends on the cap value being set with both scales in mind.

### L-2. SheafBasket._tryTransfer reverts on malformed returndata instead of returning false
- Location: `src/sheaf/SheafBasket.sol:325-331` (decode at line 330)
- Severity: Low
- Rationale: `abi.decode(returndata, (bool))` reverts when a token returns non-empty returndata shorter than 32 bytes, so `unbundle` reverts entirely instead of recording `owed` for that constituent. Standard ERC20s (32-byte bool or no return) are unaffected; the failure-isolation guarantee of unbundle does not hold for such non-standard tokens.

### L-3. LiquidityStrategy exits return USDG only; Silo can book LossRealized for value still held as WETH leftover
- Location: `src/strategies/LiquidityStrategy.sol:293-309`, `src/strategies/LiquidityStrategy.sol:351-403`
- Severity: Low
- Rationale: When the TWAP is stale or the volume cap is exhausted, `_exit` keeps WETH proceeds as `leftoverWethPerSilo` and returns only USDG, so Silo books `LossRealized` for the shortfall even though the value remains in the strategy and is recovered as earnings on a later recall. Accounting stays consistent (loss now, earnings later), but `LossRealized` can temporarily overstate economic loss for this strategy. Documented behavior in the contract NatSpec.

### I-1. Silo.setClaimSchedule is not nonReentrant
- Location: `src/Silo.sol:395`
- Severity: Info
- Rationale: Owner-only enum write with no external calls; reentry is not possible mid-function and there is no cross-function state hazard. No impact.

### I-2. Silo.withdrawETH reverts if the owner contract rejects ETH
- Location: `src/Silo.sol:271-278`
- Severity: Info
- Rationale: The final `owner.call{value}` failure reverts the whole withdrawal; the owner can use `withdraw` to receive WETH instead. Exit is never fully blocked.

### I-3. GranaryFactory.setStrategyApproval does not bound maxWeightBps
- Location: `src/GranaryFactory.sol:286-295`
- Severity: Info
- Rationale: A weight above 10000 bps (or above DEPLOY_CAP_BPS) can be stored, but `Silo.deploy` enforces both the per-strategy weight and the 2000 bps deploy cap, so the effective bound is always the deploy cap. No enforcement gap.

### I-4. Direct token donations to a Silo are unaccounted and stuck
- Location: `src/Silo.sol:241-250` (deposit delta measurement), `src/Silo.sol:403` (free() is principal-based)
- Severity: Info
- Rationale: Funds sent to a silo outside `deposit` do not increase principal and cannot be withdrawn beyond principal accounting. Standard behavior for this design; noted for completeness. Donations during a recall make `returned != reported` and revert fail-closed.

### I-5. YieldReserve.available() assumes standard ERC20 balance behavior
- Location: `src/YieldReserve.sol:141-143`
- Severity: Info
- Rationale: `balanceOf - totalReserved` reverts if balance ever fell below reserved. All reserve movements are delta-measured (`fund`) or exact (`payout`), so the invariant holds for standard tokens (WETH, USDG). A rebasing asset would break it; none is supported.

### I-6. YieldReserve.payout reverts PayoutNotFullAmount on owner mismatch
- Location: `src/YieldReserve.sol:125-131`
- Severity: Info
- Rationale: The same error covers both "owner param is not the silo owner" and "amount is not the full reserved balance". Behavior is correct (fail-closed); only the error name is misleading for the first case.

### I-7. LiquidityStrategy.balanceOf is a spot-price estimate used for proportional exit sizing
- Location: `src/strategies/LiquidityStrategy.sol:325-345`, used at `src/strategies/LiquidityStrategy.sol:293-309`
- Severity: Info
- Rationale: Spot manipulation can distort the fraction of liquidity removed on a partial withdraw, but actual proceeds are measured by balance delta and booked by Silo from measured values, so accounting cannot be inflated. Worst case is exiting slightly more or less of the position than intended.

### I-8. Executor trust assumption is bounded but real
- Location: `src/Silo.sol:283` (deploy), `src/Silo.sol:312-345` (recall paths), `src/Silo.sol:362` (creditYield)
- Severity: Info
- Rationale: The executor can deploy/recall within caps and credit yield up to YieldReserve availability, but cannot withdraw user funds or exceed the 2000 bps deploy cap and per-strategy weights. A compromised executor key can at most expose the capped deployed fraction to approved-strategy risk. By design.

### I-9. SheafBasket has no pause and no post-init admin
- Location: `src/sheaf/SheafBasket.sol` (whole file)
- Severity: Info
- Rationale: Consistent with the stated design that unbundling is free and can never be paused; noted so the absence is explicit rather than assumed.

### I-10. Silo._recall emits events after external calls
- Location: `src/Silo.sol:455-485`
- Severity: Info
- Rationale: Matches Slither `reentrancy-events` (Low there). Event values are measured after the call and no state depends on event ordering; reentry into Silo is blocked by the guard on every entry point. No impact.

## Checklist areas with no finding

- **CEI ordering:** No finding. State writes precede external calls wherever the written value is known beforehand (Silo._recall deployed debits, Silo.deploy, LendingStrategy._redeem share debit, YieldReserve.payout zeroing, SheafBasket burn-before-payout). Remaining measure-after-call patterns (Aave scaled burn, LiquidityStrategy mint tokenId) are documented in-code, run under `nonReentrant`, and use balance-delta measurement as the source of truth.
- **Unchecked return values:** No finding. All token transfers use SafeERC20. Vault/pool/router/position-manager return values are deliberately ignored in favor of balance-delta measurement. Silo._recall now captures and cross-checks `withdraw`/`withdrawAll` returns (StrategyReturnMismatch).
- **Loops containing external calls:** No finding (except L-2). Silo.recallAll isolates per-strategy failures via try/catch self-call with RecallSkipped. SheafBasket.bundle is atomic by design (any short transfer reverts the bundle before minting). SheafBasket.unbundle isolates per-token failures via _tryTransfer + owed. All loops are bounded (MAX_STRATEGIES 8, MAX_CONSTITUENTS 10).
- **Access control:** No finding. Every state-changing function is gated as designed: Silo owner/executor splits, recallOneExternal self-call-only, factory Ownable2Step setters, guardian-or-owner pause, isSilo-gated record*/credit/payout, strategy _checkSilo (caller is the silo and silo is factory-registered). createSilo/createBasket/fund/bundle/unbundle are permissionless by design over the caller's own funds.
- **Cap/weight enforcement:** No finding. Deploy enforces deploy cap + per-strategy weight + free balance. Withdraw enforces the cap on post-withdrawal principal. The loss path provably preserves the cap (deployed falls by settled, principal by at most settled, cap ≤ 10000). Factory global principal cap is enforced on deposits. SheafFactory enforces weight sum, allowlist, duplicate, and fee-cap rules.
- **Pause scope:** No finding. Guardian pause blocks only Silo.deposit, depositETH, and deploy. Withdrawals, recalls, yield claims, bundling, and unbundling are never blocked.
- **Oracle staleness/deviation:** No finding. TwapOracle reports stale when `observe` fails (insufficient history/cardinality) and LiquidityStrategy deposits revert on stale or out-of-tolerance spot. Exits degrade gracefully: stale TWAP skips the WETH swap and keeps a tracked leftover instead of blocking the exit. No other component consumes prices.
- **Approval exactness:** No finding. Every approval in src/ is for the exact amount and reset to 0 immediately after use (Silo.deploy, both lending strategies, LiquidityStrategy swap and liquidity paths). No unlimited approvals exist in src/.
