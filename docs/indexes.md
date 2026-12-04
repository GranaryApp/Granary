# Indexes

An index is a tokenized basket of Robinhood Chain stock tokens. One index token always represents the same fixed bundle of underlying tokens, defined when the index is created.

## How it works

- **Create:** anyone can create an index from allowlisted stock tokens (currently AAPL, TSLA, NVDA, SPY), choosing the weight and unit amount of each.
- **Bundle:** deposit the underlying tokens in the index's proportions and receive index tokens.
- **Unbundle:** burn index tokens and receive the underlying tokens back, in kind.
- **Hold or trade:** index tokens are standard ERC-20 tokens (18 decimals). They can be held in any wallet or traded wherever a market exists.

## Properties

- **Fully backed, in kind.** Every index token is backed by the exact underlying tokens held by the index contract. There is no rebalancing, no leverage, and no counterparty.
- **No lockup.** Unbundling is available at any time and returns the underlying tokens immediately.
- **Exit to stablecoin in the app.** Redemption is in kind by design: you receive the stock tokens themselves. The web app also offers an unbundle-and-sell flow that swaps the received stock tokens into USDG on Uniswap V3 in the same session, with a quoted estimate and a 1% slippage guard. Every constituent token carries an independent GoPlus Security scan in the app.
- **Fees.** Index creation and bundling may carry a small fee paid in index units to the protocol fee recipient. The fee is shown in the app before you confirm; if it is zero, you receive the full amount.

## Contracts

- SheafFactory (index factory): `0x32F74a4632b2AA98e683d3D28737cBDd163913Bd`
- Each index is its own contract, created through the factory and listed in the app under **Indexes**.
