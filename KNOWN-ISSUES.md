# Known Issues

Accepted static-analysis findings for the next-version contracts, with the
reason each one is accepted and how it is suppressed. A finding belongs here
only when the code is correct as written and the detector cannot see why.
Anything that is a real defect gets fixed, not listed.

Analysis tool: Slither 0.11.6. Canonical run from this directory:

```
slither .
```

`slither.config.json` supplies the `filter_paths` setting
(`test/|script/|lib/`) so the run covers `src/` only. Full results are in
`reports/slither-next-version.md`; the manual review is in
`reports/manual-review-next-version.md`.

## 1. Slither `reentrancy-balance` (High) on `Silo._recall` — accepted false positive

Slither reports two High findings with the same root cause in
`src/Silo.sol`, in `Silo._recall`:

1. `reentrancy-balance`: the balance read
   `uint256 balanceBefore = IERC20(asset).balanceOf(address(this))` before
   `IStrategy(strategy).withdrawAll(address(this))`, with the returned
   amount then derived from a second balance read.
2. `reentrancy-balance`: the same pattern around
   `IStrategy(strategy).withdraw(address(this), amount)`.

The detector's concern is that an attacker could change the contract
balance between the two reads (for example by reentering or donating) and
thereby corrupt the derived `returned` amount. That cannot happen here, for
four independent reasons:

1. **Every entry point is `nonReentrant`.** `_recall` is reachable only
   from `recall`, `recallAllFrom`, and `recallAll`, all of which carry
   `nonReentrant`. `recallOneExternal` (used by `recallAll` for
   skip-on-fail) accepts only self-calls (`msg.sender == address(this)`,
   otherwise `NotSelf`) and therefore always runs inside `recallAll`'s
   guard. No external actor can reenter a Silo while a recall is in
   flight.
2. **Checks-effects-interactions.** The settled amount is removed from
   `deployed` and `deployedPerStrategy[strategy]` *before* the external
   strategy call, so the books are already consistent while control is
   outside the contract.
3. **Manipulation fails closed.** The balance-delta `returned` must equal
   the amount the strategy reports, otherwise the call reverts with
   `StrategyReturnMismatch`. Any mid-call balance inflation (a donation, a
   fee-on-transfer surprise, a lying strategy) makes
   `returned != reported` and the whole recall reverts; no accounting
   change survives. The balance delta is the accounting source of truth,
   and it is cross-checked against the strategy's own report rather than
   trusted blindly.
4. **Only approved strategies are callable.** A Silo can only deploy to
   strategies the factory owner approved for its profile, within
   per-strategy weight and total deploy caps. There is no path for an
   arbitrary contract to be on the other side of this call.

### Suppression

The two findings are suppressed per-location, with inline comments in
`src/Silo.sol` wrapping only `Silo._recall`:

```solidity
// slither-disable-start reentrancy-balance
...
// slither-disable-end reentrancy-balance
```

This is the narrowest mechanism Slither supports for location-specific
suppression. `slither.config.json` deliberately does **not** exclude the
`reentrancy-balance` detector globally: config-level exclusion would hide
any future, genuine instance of this pattern elsewhere in `src/`. The
detector remains active for every other function.

With the suppression in place, a `slither .` run reports 63 findings
(0 High, 33 Medium, 22 Low, 6 Informational, 2 Optimization), versus 64
(2 High) without it. The only other difference is one new Informational
`assembly` finding in `SheafBasket._tryTransfer`, from the inline `mload`
that reads the transfer result word without assuming well-formed bool
returndata (the L-2 fix); the Medium and Low sets are otherwise identical.

### When this acceptance stops being valid

Revisit this entry if any of the following changes:

- a new entry point reaches `_recall` without `nonReentrant`;
- the `reported != returned` cross-check is removed or weakened;
- the CEI ordering in `_recall` is changed so accounting updates happen
  after the external call;
- unapproved strategies become deployable.

## Notes on findings that are *not* suppressed

- `reentrancy-events` (Low) on the same function: `LossRealized` /
  `LossProvisional` / `Recalled` are emitted after the strategy call by
  design, because they report the measured outcome. Benign; left visible.
- All other Slither findings (33 Medium, 22 Low, 6 Informational,
  2 Optimization) remain reported and unsuppressed. They are triaged in
  `reports/slither-next-version.md`.
