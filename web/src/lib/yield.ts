import type { Address } from "viem";

import { addresses, externalAddresses } from "./config";

/** Last measured Morpho USDG 7-day APY (2 Dec 2026), used only when the live archive read fails. */
export const MORPHO_FALLBACK_APY = 0.034;

export interface LiveRates {
  morphoApy?: number;
  layerBankApy?: number;
}

/** The lending strategy a Vault of this asset uses: LayerBank for ETH, Morpho for USDG. */
export function lendingStrategyFor(asset: Address): { address: Address; name: string } {
  return asset.toLowerCase() === addresses.weth.toLowerCase()
    ? { address: externalAddresses.aaveStrategy, name: "LayerBank WETH lending" }
    : { address: addresses.lendingStrategy, name: "Morpho USDG lending" };
}

/** Current APY of the strategy for this asset, and whether it is live or a last-known fallback. */
export function strategyApy(asset: Address, rates: LiveRates): { apy: number | undefined; live: boolean } {
  if (asset.toLowerCase() === addresses.weth.toLowerCase()) {
    return { apy: rates.layerBankApy, live: rates.layerBankApy !== undefined };
  }
  if (rates.morphoApy !== undefined) return { apy: rates.morphoApy, live: true };
  return { apy: MORPHO_FALLBACK_APY, live: false };
}

/**
 * Realistic APY on the WHOLE Vault principal. Only `weightBps` of principal can sit in the strategy
 * (never more than the 20% deploy cap); the rest stays idle and earns nothing.
 */
export function effectiveApy(strategyApyValue: number | undefined, weightBps: number, deployCapBps = 2000) {
  if (strategyApyValue === undefined) return undefined;
  const share = Math.min(weightBps, deployCapBps) / 10_000;
  return strategyApyValue * share;
}

/** Yield on the current deployed amount only, as an APY on the whole principal. */
export function currentVaultApy(strategyApyValue: number | undefined, principal: bigint, deployed: bigint) {
  if (strategyApyValue === undefined || principal === 0n) return undefined;
  return strategyApyValue * (Number(deployed) / Number(principal));
}

/**
 * Largest amount the owner can withdraw right now without a recall.
 * Silo._withdraw requires amount <= free and deployed <= (principal - amount) * cap / 10_000.
 */
export function maxWithdrawable(principal: bigint, deployed: bigint, deployCapBps: number): bigint {
  const free = principal - deployed;
  if (deployed === 0n) return free;
  if (deployCapBps === 0) return 0n;
  const cap = BigInt(deployCapBps);
  // smallest principal that still keeps `deployed` under the cap (rounded up)
  const minPrincipal = (deployed * 10_000n + cap - 1n) / cap;
  const byCap = principal > minPrincipal ? principal - minPrincipal : 0n;
  return byCap < free ? byCap : free;
}

/**
 * Smallest single deploy the executor's gas-vs-yield guard accepts (30-day yield >= 3x gas).
 * Derived from the executor env: GRANARY_APY_WETH=0.006 (LayerBank live ~0.6%), GRANARY_APY_USDG=0.035,
 * GRANARY_PROFIT_DAYS=30, GRANARY_MIN_YIELD_TO_GAS=3. Change these together with the executor env.
 */
export const MIN_PROFITABLE_DEPLOY_ETH = 55_000_000_000_000_000n; // 0.055 ETH
export const MIN_PROFITABLE_DEPLOY_USDG = 16_000_000n; // 16 USDG (6 decimals)

export function minProfitableDeploy(asset: Address): bigint {
  return asset.toLowerCase() === addresses.weth.toLowerCase() ? MIN_PROFITABLE_DEPLOY_ETH : MIN_PROFITABLE_DEPLOY_USDG;
}

/**
 * What the executor will deploy next (mirrors plan_actions in executor/executor.py):
 * min(room under the deploy cap, principal x profile weight - already deployed).
 */
export function plannedDeploy(principal: bigint, deployed: bigint, maxDeployable: bigint, weightBps: number): bigint {
  const byWeight = (principal * BigInt(weightBps)) / 10_000n;
  const roomByWeight = byWeight > deployed ? byWeight - deployed : 0n;
  return maxDeployable < roomByWeight ? maxDeployable : roomByWeight;
}

/** Smallest deposit for which a fresh Vault of this profile clears the executor guard. */
export function minDepositToEarn(asset: Address, weightBps: number, deployCapBps = 2000): bigint | undefined {
  const share = BigInt(Math.min(weightBps, deployCapBps));
  if (share === 0n) return undefined;
  const min = minProfitableDeploy(asset);
  return (min * 10_000n + share - 1n) / share;
}
