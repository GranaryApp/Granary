# Self-review findings

Issues found in our own review passes, with the status of each one. Nothing here came from an outside report. Every number is checkable against the contracts and the JSON endpoints (`/api/protocol`, `/api/timelock-queue`, `/api/losses` on usegranary.app).

## 2026-12-04

- **Deposit caps were unlimited — fixed, executing Sunday.** The factory caps read 0/0 (no limit). Caps of 1,000 USDG / 0.25 ETH global and 100 USDG / 0.05 ETH per vault are scheduled in the timelock (operation `0x48ea91a2e73869bcd82299e1104f2c67e7fd8ad63c73bea45b31cb8f9a5c073b`) and execute Sunday 7:09 AM UTC after the public 48-hour delay.
- **Profile limits did not match our copy — fixed.** The effective deployed maximum is `min(2000 bps, sum of profile weights)`: Saver maxes at 10% deployed, Steady at 16%, not the 20% the site implied for every profile. Max Yield can place the full 20% in a single strategy. Profiles are now described as preference tiers with the real per-profile maximums shown across the site and docs.
- **The weight setter does not validate the sum — fixed in next version.** `setStrategyApproval` accepts weights without checking the sum stays at or below 2,000 bps. The deploy-time cap (`ExceedsCap` in Silo.sol) protects funds, but a bad configuration can be saved. Setter validation (sum ≤ 2000, reject weight 0 for approved strategies) plus an invariant test are recorded in `contracts/NEXT-VERSION-MIGRATION.md` under "Deferred to the following version".
- **The loss endpoint failed under load — fixed.** `/api/losses` returned 502 when the RPC log scan hit its limits. Fixed with retries, chunked scanning, and a `complete`/`skippedRanges` flag so a partial scan is labeled as partial.
- **Test coverage was thinner than it should be — fixed.** Branch coverage on the next-version branch sat at 56.67%. It is now 98.10% (206/210) with 241 tests passing; the four remaining branches are documented as unreachable in `reports/coverage.md`.
- **The reserve is empty and the rule was unwritten — rule published, funding next.** The YieldReserve holds 0 in both assets. The funding rule is published (same-asset funding, 10% of deployed principal target, topped up before public deposits open wider), and the balance stays stated as 0 until the first funding lands.
