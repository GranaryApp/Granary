# Contracts

All contracts are deployed on Robinhood Chain (4663) and verified on Sourcify (exact match).

| Contract | Address | Purpose |
|---|---|---|
| GranaryFactory | `0xa807Ef740F2c578947473619a49d243EbE2D1cA2` | Creates vaults, holds profiles, strategy approvals and caps |
| SiloImpl | `0xd1F317dCE23Fc9C430Dc0039c2427EE8bb5Ab7E5` | Vault implementation (each vault is a clone) |
| YieldReserve | `0xfd6Ca76A67C9cC3924a1e157b24fcB70AC0aa73d` | Pre-funded bonus-yield reserve |
| TwapOracle | `0x4d828BD4a4c277f0d83e5E791c51867a9664870E` | Time-weighted price checks for liquidity strategy |
| LendingStrategy | `0x7648e6843548eE5c29A0c8901A128563Bc656621` | USDG lending via Morpho Steakhouse vault |
| AaveLendingStrategy | `0xc4b5357534af8aBD365a60C17AC53BF8bc2962Bc` | WETH lending via LayerBank (Aave V3) |
| LiquidityStrategy | `0x15057c7F67D8063be7210a5C5b5a6Cf2f3f3FF03` | USDG liquidity on Uniswap V3 with TWAP guardrails |
| SheafFactory | `0x32F74a4632b2AA98e683d3D28737cBDd163913Bd` | Creates indexes |
| SheafBasketImpl | `0x4948c56daA996F91aF8635AF083a4aDA6dB55358` | Index implementation (each index is a clone) |
| GranaryTimelock | `0xd6a29EFCEc8f30F40153E95ca90FCeBF892818a5` | Timelock for sensitive protocol changes |

## Key external contracts Granary integrates with

| Contract | Address |
|---|---|
| WETH | `0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73` |
| USDG | `0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168` |
| Morpho Steakhouse USDG vault | `0xBeEff033F34C046626B8D0A041844C5d1A5409dd` |
| LayerBank Pool (Aave V3) | `0x433e21dC2BF027910B1635653c2Eb630bC7dAD43` |
| Uniswap V3 Factory | `0x1f7d7550B1b028f7571E69A784071F0205FD2EfA` |
| Uniswap V3 NonfungiblePositionManager | `0x73991a25C818Bf1f1128dEAaB1492D45638DE0D3` |

## Roles

- **Owner (GranaryTimelock):** `0xd6a29EFCEc8f30F40153E95ca90FCeBF892818a5` — owns the factory, yield reserve, and index factory; sets strategy approvals and caps through operations scheduled publicly with a 48-hour delay. Cannot withdraw user funds.
- **Executor:** the protocol automation wallet — can deploy and recall between vaults and approved strategies, and credit bonus yield from the reserve. Cannot withdraw user funds to any wallet.
- **Guardian (Safe multisig, 2-of-3):** `0xf128e7c11ac38a718b5f404803ae0f937824bc4d` — can pause new deposits at the factory level in an emergency. Pausing never blocks withdrawals or recalls.
- **Fee recipient:** receives index mint fees if any are charged.

Explorer: https://robinhoodchain.blockscout.com
