# Yield and fees

## Where yield comes from

Yield comes from the strategies your vault deploys into:

- **Lending yield** from supplying USDG (Morpho) or WETH (LayerBank) to borrowers.
- **Trading fees** from Uniswap V3 liquidity positions.

Rates are set by those markets, not by Granary, and they change over time. Granary does not promise any APY. What you see in the app as your vault's earnings is measured on-chain: when a strategy returns more than was deployed, the difference is added to your principal.

## The yield reserve (bonus rail)

Separately from strategy earnings, Granary operates a **YieldReserve**: a pre-funded contract that can credit bonus yield to vaults. When bonus yield is credited to your vault, you claim it from the vault page and it is paid from the reserve. Bonus yield is only ever paid from funds actually deposited into the reserve — it is never minted or taken from other users.

- YieldReserve: `0x9181015FcC9ff9f57e44811bF0762bf89487bd74`

## Fees

- **Vaults:** no deposit fee, no withdrawal fee, no performance fee is charged by the vault contracts. Strategy earnings go to your principal in full.
- **Indexes:** bundling may include a small mint fee in index units (shown before you confirm; currently zero on the test index).
- **Network gas:** you pay Robinhood Chain gas for your own transactions (create, deposit, withdraw, recall, bundle, unbundle). Executor transactions are paid by the protocol.
