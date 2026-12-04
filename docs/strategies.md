# Strategies

Strategies are the contracts that put the deployed slice of your vault to work. Each strategy accepts one asset, tracks every vault's position separately, and can only return funds to the vault that deposited them.

## Live strategies

### LendingStrategy (USDG)

Supplies USDG to the Morpho Steakhouse USDG vault (an ERC-4626 vault) and earns lending yield. Positions are tracked per vault by share balance.

- Contract: `0x7648e6843548eE5c29A0c8901A128563Bc656621`
- Underlying: Morpho Steakhouse USDG vault `0xBeEff033F34C046626B8D0A041844C5d1A5409dd`

### AaveLendingStrategy — WETH lending via LayerBank (Aave V3 fork)

Supplies WETH to the LayerBank lending market (Aave V3 style) on Robinhood Chain and earns supply yield. Positions are tracked per vault in scaled aToken units and valued with the reserve's income index.

- Contract: `0xc4b5357534af8aBD365a60C17AC53BF8bc2962Bc`
- Underlying: LayerBank Pool `0x433e21dC2BF027910B1635653c2Eb630bC7dAD43`, aToken lRobWETH `0xd94b08633ac67224C8E63b1949DB29b250dBe3B8`

### LiquidityStrategy (USDG)

Provides liquidity on Uniswap V3 within guardrails: full-range positions, a TWAP deviation check before minting (the strategy refuses to enter when spot price deviates from the time-weighted average), slippage limits, and a volume cap.

- Contract: `0x15057c7F67D8063be7210a5C5b5a6Cf2f3f3FF03`

## How strategies are approved

- A strategy can only receive funds from vaults whose profile has it **approved**, with a **maximum weight** per profile (currently 5% of principal for Saver up to 20% for Max Yield, for every live strategy).
- Approvals are set by the GranaryTimelock owner through `GranaryFactory.setStrategyApproval`, scheduled publicly with a 48-hour delay, and are publicly readable on-chain.
- A strategy only accepts calls from vaults registered with the factory, acting for themselves. No externally owned account can deposit into or withdraw from a strategy directly.
- All token approvals a strategy grants are exact-amount and reset to zero after use.

## Earnings

Strategy earnings compound into your principal: when funds are recalled, anything returned above the amount originally deployed is added to your vault's principal and recorded on-chain as earnings. Your deployable cap then grows with your principal.
