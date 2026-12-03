# Live mainnet tests — 3 Dec 2026

All transactions below were executed on Robinhood Chain mainnet (4663) with real funds, each simulated with `eth_call` before broadcast.

## Executor deploy path (first live proof)

- Test vault `0xDAb9d8E4230653BA93a522cAF245BC0aa5cc0308` (profile 5) funded with 0.006 ETH.
- The executor's gas-vs-yield guard correctly skipped the deploy first (30-day expected yield below 3x gas cost).
- One manual executor run with the guard threshold overridden for the test deployed 0.0012 ETH to LayerBank via AaveLendingStrategy: tx `0x687b81ee4d0ea8dfa0228203263e183509e7622fad6825dfe06df4894281b9c7`.
- Withdraw above the deploy cap reverted with `WithdrawBreachesCap` (simulation).
- Owner-initiated deploy reverted with `NotExecutor` (simulation) — only the executor can deploy.
- Harvest (`recallAll` by the vault owner) booked +3,769,422 wei of earnings to principal: tx `0x6c8ff85f713b760185c8009d7f0baf887b5574db49f1f17a1005bf939d41a399`.
- Full withdraw returned the vault to empty: tx `0x12d16e95a833b350f82d1f875c813a73e6f5e45c895f76f886546caacab2ac5d`.

## USDG vault deposit (first live proof)

- Vault `0x02135Fa1156d54E967E9Aaa7Ad1E15F4825F59C4` created (profile 5, Max Yield): tx `0xd88b867a2b4f15f0a6c890675bfb5c04b3f33b274600d5621c4953f636588dc0`.
- 10 USDG deposited: tx `0xa8c166f9f32f5a9d4df5b373fabe639ea7315f998fe809603be64a9dc6529d69` (principal verified on-chain: 10,000,000).
- Executor deployed 2 USDG (20% profile cap) to Morpho via LendingStrategy: tx `0x638db472cc147bcca8a8c914edc12a017892da31611205303991b6f7cd2a7fc2`.

## Index bundle / unbundle (first live proof)

- Bought 0.0011 AAPL and 0.0022 NVDA with USDG on Uniswap v3 fee-500 pools.
- Bundled 1 unit of the Granary Tech Duo Index (GDUO `0xc563D76f17C9b2481576bc98fFB993070802a3bD`): tx `0xa6cc0ff6d97da96133f820a2760a7616abeef9dbf5ab38e74574ae49335a33d7` (received 0.997 GDUO after the 30 bps mint fee).
- Unbundled back to the underlying stocks: tx `0x61acd120e53f772646e0e5b0e06778a4fa812f04d78a8fa924334ced070bcae4`.

## Harvest rebalance

- Vault `0x22FC7F8F2a8356685c952536872f51CF0A404e42` (profile 0, Saver) held a 2 USDG Morpho position above its 5% profile weight from an early test. `recallAll` by the owner returned it to idle and booked +0.000207 USDG earnings: tx `0xac019ebe3d507db917a3f440ddac242e7559defef4352ebe06fb889c48cf9de2`.
