# Security model

Granary is designed so that the worst case is bounded by the contracts, not by trust in the team.

## What the contracts guarantee

- **Your vault, your keys.** Only your wallet can withdraw from your vault. There is no admin withdrawal function.
- **20% deployment cap.** At most 20% of your principal can ever be deployed into strategies, enforced on-chain on every deploy and every withdrawal.
- **Per-strategy weight limits.** Each approved strategy has a maximum share of your principal per profile, enforced on-chain.
- **Isolated positions.** Strategies track each vault's position separately and can only return funds to the vault that deposited them. One vault's activity cannot touch another vault's funds.
- **Registered-vault checks.** Strategies only accept calls from vaults registered with the factory, acting for themselves.
- **Exact approvals.** Token approvals granted by strategies are exact-amount and reset to zero after each use. No standing unlimited approvals.
- **Balance-delta accounting.** Deposits and withdrawals are measured by actual balance changes, not by trusting return values.

## What the privileged roles can and cannot do

| Role | Can | Cannot |
|---|---|---|
| Timelock (owner) | Approve/remove strategies, set caps, manage index allowlist, after a 48-hour public delay | Withdraw or move user funds, act without the delay |
| Executor | Deploy/recall between vaults and approved strategies, credit reserve bonuses | Withdraw to any wallet, exceed caps, change profiles |
| Guardian | Pause new deposits | Block withdrawals or recalls, move funds |

All owner changes go through the GranaryTimelock: operations are scheduled publicly and execute only after a 48-hour delay. The Safe multisig is the guardian.

## Testing and verification

- 129 automated tests pass, including a live fork test against Robinhood Chain mainnet state.
- All 10 protocol contracts are verified on Sourcify with exact-match source.
- The full pipeline — create vault, deposit, deploy, recall, withdraw, bonus-yield claim, index bundle/unbundle — has been exercised with real funds on mainnet for both ETH and USDG vaults.

## Risk notes

- Strategy yield depends on external markets (Morpho, LayerBank, Uniswap). If an underlying market has an incident, the deployed slice (at most 20% of your principal) is exposed to it.
- The executor is a single automated wallet. If it goes offline, your funds stay where they are — deposits, withdrawals, and recalls by you keep working.
- Smart-contract risk exists in any on-chain protocol. The 20% cap bounds, but does not eliminate, strategy risk.
