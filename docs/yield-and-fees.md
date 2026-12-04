# Yield and fees

## Where yield comes from

Yield comes from the strategies your vault deploys into:

- **Lending yield** from supplying USDG (Morpho) or WETH (LayerBank) to borrowers.
- **Trading fees** from Uniswap V3 liquidity positions.

Rates are set by those markets, not by Granary, and they change over time. Granary does not promise any APY. What you see in the app as your vault's earnings is measured on-chain: when a strategy returns more than was deployed, the difference is added to your principal.

## The yield reserve (bonus rail)

Separately from strategy earnings, Granary operates a **YieldReserve**: a pre-funded contract that can credit bonus yield to vaults. When bonus yield is credited to your vault, you claim it from the vault page and it is paid from the reserve. Bonus yield is only ever paid from funds actually deposited into the reserve — it is never minted or taken from other users.

**Reserve funding rule.** The reserve is funded in the same asset as the vault it backs: USDG vaults are backed by USDG in the reserve, ETH vaults by ETH. A loss in one asset is only ever covered by reserve funds held in that same asset; reserve funds in a different asset do not count as cover. The funding target is 10% of deployed principal, and the reserve is topped up to that target before deposits are opened to the public. The live reserve balance per asset is shown on the About page.

- YieldReserve: `0xfd6Ca76A67C9cC3924a1e157b24fcB70AC0aa73d`

## Fees

- **Vaults:** no deposit fee, no withdrawal fee, no performance fee is charged by the vault contracts. Strategy earnings go to your principal in full.
- **Indexes:** bundling may include a small mint fee in index units, shown before you confirm.
- **Network gas:** you pay Robinhood Chain gas for your own transactions (create, deposit, withdraw, recall, bundle, unbundle). Executor transactions are paid by the protocol.
