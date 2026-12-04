# Granary Incident Runbook

Internal operations document. Not legal advice. Contact: usegranary@gmail.com.

## Key facts

- Chain: Robinhood Chain mainnet (4663). RPC: https://rpc.mainnet.chain.robinhood.com (fallback: https://robinhood.drpc.org).
- Factory: 0xa807Ef740F2c578947473619a49d243EbE2D1cA2
- YieldReserve: 0xfd6Ca76A67C9cC3924a1e157b24fcB70AC0aa73d
- SheafFactory: 0x32F74a4632b2AA98e683d3D28737cBDd163913Bd
- Timelock: 0xd6a29EFCEc8f30F40153E95ca90FCeBF892818a5 (48h delay)
- Protocol Safe (2-of-3): 0xf128e7c11ac38a718b5f404803ae0f937824bc4d
- Executor bot wallet: 0xF42dC3232a4299A08e82E05A739CA7e54bf5fd61
- Deployer / fee recipient wallet: 0x414657f6828718Fd70cffcF2EC9c667A28627f98

Ownership: the Timelock owns the factory, reserve, and SheafFactory (transfer executed 4 Dec 2026, tx 0xe73f11d50114acf7bbfb091aa759907083976553ae3daf08446c69885ea0d5b9; verified on-chain). Every admin change waits 48 hours in the timelock queue, visible publicly on the About page. The Safe remains guardian and can pause deposits instantly.

Pause test evidence: guardian pause was exercised on mainnet on 2 Dec 2026 (pause tx 0x65488678, unpause tx 0x2ead07bf): deposits blocked, withdrawals stayed open, createSilo was not blocked. Target response time for a pause decision: under 30 minutes from a credible report, given 2 reachable Safe signers.

## 1. Pause deposits

Trigger: suspected exploit, broken strategy, or bad market conditions.

1. The guardian (the Safe) calls `setDepositsPaused(true)` on the factory. This stops new deposits and new vault creation.
2. Withdrawals are never paused by design. Do not promise users otherwise.
3. Announce on the site and X: deposits paused, withdrawals open, reason, next update time (UTC).
4. Unpause the same way with `setDepositsPaused(false)` once resolved.

Note: only the guardian or the owner can pause. After the timelock transfer, the owner path takes 48h, so the guardian Safe is the emergency path. Keep at least 2 Safe signers reachable.

## 2. Executor down or out of gas

Trigger: no executor activity for more than 6 hours, or repeated failed runs.

1. Check the executor wallet balance (0xF42dC3232a4299A08e82E05A739CA7e54bf5fd61). Top up ETH from the deployer wallet if low.
2. Run `python3 executor.py status` to see vault states. The executor only deploys, recalls, and compounds inside vaults; it cannot move funds out.
3. If a run failed mid-sequence, check on-chain state before re-running. The script re-reads state each run and skips work already done.
4. User impact while down: deposits still work, deployed funds stay deployed, withdrawals of free balance still work. Recall of deployed funds waits for the executor (or the vault owner can trigger recall paths the contracts expose).

## 3. Strategy market incident (Morpho / LayerBank / Uniswap)

Trigger: market exploit, frozen withdrawals, or severe depeg at an underlying venue.

1. Pause deposits (section 1).
2. Executor recalls from the affected strategy (`recallAll` per vault). Losses, if any, are booked as realized loss by the vault accounting; remaining principal stays withdrawable.
3. Revoke the strategy approval on the factory (owner action; 48h via timelock after the transfer, immediate while the Safe is owner). Until revoked, the executor must be stopped from re-deploying into it: disable the executor cron first.
4. Post an incident note: what happened, how much was deployed there (at most 20% of any vault), what was recovered, what happens next. Times in UTC.

## 4. Wrong address or broken UI

Trigger: site shows wrong contracts, zero balances, or failed reads.

1. Verify the on-chain truth first (factory owner, vault count, a known vault balance) via cast or the explorer. Never trust the UI alone.
2. Contract addresses live in Vercel env vars (`NEXT_PUBLIC_GRANARY_FACTORY`, `NEXT_PUBLIC_YIELD_RESERVE`, `NEXT_PUBLIC_SHEAF_FACTORY`, `NEXT_PUBLIC_GRANARY_TIMELOCK`, strategy and token addresses) and in `src/lib/config.ts` (external addresses). Fix, redeploy, then verify the live site reads the right factory.
3. If RPC reads fail, the app falls back to dRPC automatically. If both are down, reads fail closed with empty states; no funds are at risk from a read outage.

## 5. Safe signer unavailable or key compromised

1. 2-of-3: one signer down is survivable. Replace a signer with a Safe `swapOwner` transaction signed by the other two.
2. If a signer key is compromised, treat as urgent: swap the owner out immediately, then review every pending Safe and timelock operation.
3. After the timelock transfer, a compromised Safe can still pause deposits (guardian) and propose timelock operations, but cannot move ownership or funds instantly. Cancel malicious timelock operations with `cancel` before the 48h delay expires.

## 6. Timelock operation execution (4 Dec 2026 transfer)

1. Operation 0xba4564d200337f964219e00ad45e86b3acc198922a981e2525a69ddbd3c613e7 becomes ready ~09:19 WIB on 4 Dec 2026.
2. The Safe calls `executeBatch` on the Timelock with the scheduled payload (acceptOwnership on factory, reserve, SheafFactory). Payload record: granary-admin/timelock-accept-meta.json.
3. Verify `owner()` on all three contracts equals the Timelock address.
4. Update site copy: remove "scheduled to move" wording, state the Timelock owns the factory and admin changes wait 48h.

## Communication rules

- English only in public copy. Times in UTC, 12-hour format.
- State facts and amounts from on-chain reads, not from memory.
- Never promise an APY or a recovery outcome.
