# How Granary works

Granary has three moving parts: **vaults**, **strategies**, and **indexes**.

## Vaults

A vault is a personal smart contract that holds your deposit. When you create a vault you choose:

- an **asset** — ETH or USDG, and
- a **risk profile** — Saver, Steady, Balanced, Growth, Bold, or Max Yield.

Your vault is yours alone. It is not pooled with other users' funds, and only your wallet can withdraw from it.

## The 20% rule

Granary never deploys more than **20% of your vault's principal** into strategies. The other 80%+ stays idle in your vault, untouched. This cap is enforced by the contracts themselves — it is not a policy the team can quietly change for your vault.

When you withdraw, the contracts check that the withdrawal would not push the deployed share above 20% of your remaining principal. If it would, recall some deployed funds first (one click in the app), then withdraw.

## Automation

An automated executor watches vaults and:

- deploys idle funds into approved strategies, up to the 20% cap and each strategy's per-profile weight limit,
- compounds earnings back into your principal when they build up,
- simulates every transaction before sending it and skips anything that would fail.

The executor can only move funds between your vault and approved strategies. It cannot withdraw to any wallet, cannot change your profile, and cannot touch the 80% that stays idle.

## Indexes

Indexes are tokenized baskets of Robinhood Chain stock tokens (such as AAPL, TSLA, NVDA, SPY). One index token represents a fixed bundle of the underlying tokens. You can bundle the underlying tokens into index tokens, trade or hold the index token, and unbundle back into the underlying tokens at any time. See [Indexes](indexes.md).
