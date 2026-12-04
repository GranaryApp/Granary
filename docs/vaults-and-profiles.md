# Vaults and risk profiles

## Creating a vault

1. Connect your wallet on the Granary app.
2. Go to **Create**.
3. Pick an asset (ETH or USDG) and a risk profile.
4. Confirm the transaction. Your vault is deployed and linked to your wallet.
5. Deposit. For ETH vaults you can deposit native ETH directly; it is wrapped to WETH inside the vault.

You can create multiple vaults — for example one ETH vault and one USDG vault, or several with different profiles.

## Risk profiles

| Profile | Max per strategy | For whom |
|---|---|---|
| Saver | 5% | Lowest risk appetite; only a small slice is ever deployed |
| Steady | 8% | Slightly more deployment, still defensive |
| Balanced | 11% | Middle of the road |
| Growth | 14% | More weight toward higher-yield strategies |
| Bold | 17% | High weight toward the highest-yield strategies |
| Max Yield | 20% | Maximum strategy weight the contracts allow |

Every profile is bound by the same hard rules:

- **At most 20% of principal deployed**, enforced on-chain at deploy time (`Silo.deploy` reverts above the cap, whatever the configured weights say).
- Each strategy has a **maximum weight per profile** (5% for Saver up to 20% for Max Yield), set by the protocol timelock owner after a 48-hour public delay. The executor can never exceed it. The effective maximum per profile is the lower of 20% and the sum of its strategy weights: Saver caps at 10% deployed in total, Steady at 16%, and only Balanced and above can reach the full 20%. Max Yield can place that entire 20% in a single strategy, so one strategy failure there can lose the full deployed share.
- Only **approved strategies** for your profile can receive funds. Approvals are visible on-chain.

## Depositing and withdrawing

- **Deposit** any amount at any time. Deposits increase your principal.
- **Withdraw** free (undeployed) funds at any time. If a withdrawal would leave more than 20% of your remaining principal deployed, recall deployed funds first — the app shows your deployed and free balances.
- **Recall** pulls funds out of a strategy back into your vault. Earnings made by the strategy are added to your principal when recalled.

There are no lockups and no withdrawal queues. If a strategy's underlying market is liquid, your recall settles in the same transaction.
