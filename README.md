# Granary

Granary is a vault protocol on Robinhood Chain (chain ID 4663). Users create
their own vaults ("Silos") for ETH or USDG, pick a profile (a preference for
how the deployed share is spread across strategies), and a capped share of
each deposit is deployed into approved yield strategies. Users can
also bundle tokenized stocks into on-chain indexes ("Sheaves").

Live app: https://www.usegranary.app

## How it works

- Each user gets a personal vault contract (a Silo clone) created by the
  factory. The vault owner is the only account that can withdraw principal.
- At most 20% of a vault's principal may be deployed into strategies at any
  time (one protocol-wide cap, `DEPLOY_CAP_BPS`, a compile-time constant
  enforced on-chain; profiles only change how that 20% is spread across
  strategies, never the total). The rest stays idle in the vault.
- An executor account deploys and recalls funds within those caps. It cannot
  withdraw principal to itself and cannot exceed the caps.
- Strategy earnings compound into principal when recalled. Losses are booked
  against principal when realized (see `Silo._recall`).
- Indexes (Sheaves) are ERC-20 baskets of allowlisted stock tokens, minted
  and redeemed in kind at fixed unit amounts.

## Deployed contracts (Robinhood Chain mainnet, 4663)

| Contract | Address |
| --- | --- |
| GranaryFactory | `0xa807Ef740F2c578947473619a49d243EbE2D1cA2` |
| Silo implementation | `0xd1F317dCE23Fc9C430Dc0039c2427EE8bb5Ab7E5` |
| YieldReserve | `0xfd6Ca76A67C9cC3924a1e157b24fcB70AC0aa73d` |
| TwapOracle | `0x4d828BD4a4c277f0d83e5E791c51867a9664870E` |
| LendingStrategy (USDG) | `0x7648e6843548eE5c29A0c8901A128563Bc656621` |
| LiquidityStrategy (USDG) | `0x15057c7F67D8063be7210a5C5b5a6Cf2f3f3FF03` |
| AaveLendingStrategy — WETH lending via LayerBank (Aave V3 fork) | `0xc4b5357534af8aBD365a60C17AC53BF8bc2962Bc` |
| SheafFactory | `0x32F74a4632b2AA98e683d3D28737cBDd163913Bd` |
| SheafBasket implementation | `0x4948c56daA996F91aF8635AF083a4aDA6dB55358` |
| GranaryTimelock | `0xd6a29EFCEc8f30F40153E95ca90FCeBF892818a5` |

Factory ownership sits with the GranaryTimelock
(`0xd6a29EFCEc8f30F40153E95ca90FCeBF892818a5`): sensitive changes are
scheduled publicly and execute only after a 48-hour delay. The 2-of-3 Safe
(`0xf128e7c11ac38a718b5f404803ae0f937824bc4d`) is the guardian and can pause
new deposits in an emergency; pausing never blocks withdrawals.

All contracts are verified on Sourcify (exact match). External addresses
(Uniswap, Morpho, LayerBank, stock tokens) are listed in
`deployments/robinhood-chain.json`.

## Repository layout

- `src/` — protocol contracts
- `test/` — Foundry tests (unit, fuzz, invariant, fork)
- `script/` — deployment scripts
- `docs/` — protocol documentation
- `deployments/` — external address book
- `web/` — the web app (Next.js), live at https://www.usegranary.app

## Build and test

```bash
forge install
forge build
forge test
```

Solidity 0.8.24, optimizer 200 runs, EVM version shanghai (see
`foundry.toml`).

## Security status

The deployed contracts on this branch are covered by 129 tests (unit, fuzz, invariant, and fork tests against live Robinhood Chain contracts). The next-version branch carries the hardened code with 241 tests and 98.10% branch coverage; its coverage report is `reports/coverage.md` on that branch. A Slither scan of `src/` reports no High-severity findings; the full scan is in `reports/slither.md`.

Use at your own risk. Deposit only what you can afford to lose.

## License

MIT
