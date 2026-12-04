"use client";

import Link from "next/link";
import type { Address } from "viem";
import { useAccount, useBalance, useReadContract, useReadContracts } from "wagmi";

import { useEffect, useState } from "react";

import { AddressLink, StatTile } from "@/components/Common";
import { useBasketAddresses } from "@/hooks/useBaskets";
import { useMySiloAddresses, useSiloPositions } from "@/hooks/useSilos";
import { erc20Abi, sheafBasketAbi, siloAbi } from "@/lib/abis";
import { addresses, assetByAddress, isConfigured, profileLabel } from "@/lib/config";
import { formatAmount } from "@/lib/format";
import { maxWithdrawable } from "@/lib/yield";
import { ConnectPrompt } from "@/components/ConnectPrompt";
import { PageHeader } from "@/components/PageHeader";

interface VaultRow {
  address: Address;
  asset: Address;
  profileId: number;
  principal: bigint;
  deployed: bigint;
  free: bigint;
  creditedYield: bigint;
  deployCapBps: number;
  strategiesUsedCount: number;
}

const VAULT_FIELDS = 8;

/** Strategy earnings not yet harvested (value above deployed), reported up for the totals. */
function UnrealisedCell({
  silo,
  count,
  decimals,
  symbol,
  onValue,
}: {
  silo: Address;
  count: number;
  decimals: number;
  symbol: string;
  onValue: (silo: Address, value: bigint) => void;
}) {
  const { unrealised } = useSiloPositions(silo, count);
  useEffect(() => {
    onValue(silo, unrealised);
  }, [silo, unrealised, onValue]);
  return (
    <dd className="font-mono font-semibold">
      {formatAmount(unrealised, decimals)} {symbol}
    </dd>
  );
}

export default function PortfolioPage() {
  const { address: account, isConnected } = useAccount();
  const silos = useMySiloAddresses();
  const baskets = useBasketAddresses();

  const ethBalance = useBalance({ address: account, query: { enabled: Boolean(account) } });
  const usdgBalance = useReadContract({
    address: addresses.usdg,
    abi: erc20Abi,
    functionName: "balanceOf",
    args: account ? [account] : undefined,
    query: { enabled: Boolean(account) && isConfigured },
  });

  const siloAddresses = (silos.data ?? []) as Address[];
  const vaultReads = useReadContracts({
    contracts: siloAddresses.flatMap((silo) => [
      { address: silo, abi: siloAbi, functionName: "asset" as const },
      { address: silo, abi: siloAbi, functionName: "profileId" as const },
      { address: silo, abi: siloAbi, functionName: "principal" as const },
      { address: silo, abi: siloAbi, functionName: "deployed" as const },
      { address: silo, abi: siloAbi, functionName: "free" as const },
      { address: silo, abi: siloAbi, functionName: "creditedYield" as const },
      { address: silo, abi: siloAbi, functionName: "deployCapBps" as const },
      { address: silo, abi: siloAbi, functionName: "strategiesUsedCount" as const },
    ]),
    query: { enabled: isConfigured && siloAddresses.length > 0 },
  });

  const vaults: VaultRow[] = siloAddresses.flatMap((silo, index) => {
    const base = index * VAULT_FIELDS;
    const value = <T,>(offset: number): T | undefined => {
      const item = vaultReads.data?.[base + offset];
      return item?.status === "success" ? (item.result as T) : undefined;
    };
    const asset = value<Address>(0);
    if (asset === undefined) return [];
    return [
      {
        address: silo,
        asset,
        profileId: value<number>(1) ?? 0,
        principal: value<bigint>(2) ?? 0n,
        deployed: value<bigint>(3) ?? 0n,
        free: value<bigint>(4) ?? 0n,
        creditedYield: value<bigint>(5) ?? 0n,
        deployCapBps: value<number>(6) ?? 2000,
        strategiesUsedCount: Number(value<bigint>(7) ?? 0n),
      },
    ];
  });

  const sumByAsset = (pick: (vault: VaultRow) => bigint) => {
    let eth = 0n;
    let usdg = 0n;
    for (const vault of vaults) {
      if (vault.asset.toLowerCase() === addresses.weth.toLowerCase()) eth += pick(vault);
      else if (vault.asset.toLowerCase() === addresses.usdg.toLowerCase()) usdg += pick(vault);
    }
    return { eth, usdg };
  };
  const principalTotals = sumByAsset((vault) => vault.principal);
  const yieldTotals = sumByAsset((vault) => vault.creditedYield);
  const [unrealisedByVault, setUnrealisedByVault] = useState<Record<string, bigint>>({});
  const reportUnrealised = (silo: Address, value: bigint) =>
    setUnrealisedByVault((prev) => (prev[silo] === value ? prev : { ...prev, [silo]: value }));
  const unrealisedTotals = sumByAsset((vault) => unrealisedByVault[vault.address] ?? 0n);

  const holdingReads = useReadContracts({
    contracts: baskets.basketAddresses.flatMap((basket) => [
      { address: basket, abi: sheafBasketAbi, functionName: "name" as const },
      { address: basket, abi: sheafBasketAbi, functionName: "symbol" as const },
      { address: basket, abi: sheafBasketAbi, functionName: "balanceOf" as const, args: [account as Address] as const },
    ]),
    query: { enabled: isConfigured && Boolean(account) && baskets.basketAddresses.length > 0 },
  });

  const holdings = baskets.basketAddresses.flatMap((basket, index) => {
    const base = index * 3;
    const value = <T,>(offset: number): T | undefined => {
      const item = holdingReads.data?.[base + offset];
      return item?.status === "success" ? (item.result as T) : undefined;
    };
    const balance = value<bigint>(2);
    if (balance === undefined || balance === 0n) return [];
    return [{ address: basket, name: value<string>(0) ?? "Index", symbol: value<string>(1) ?? "", balance }];
  });

  const vaultsLoading = silos.isLoading || (siloAddresses.length > 0 && vaultReads.isLoading);
  const holdingsLoading = baskets.isLoading || (baskets.basketAddresses.length > 0 && holdingReads.isLoading);

  return (
    <div>
      <PageHeader section="Vaults" title="Portfolio" mark="sheaf">
        Everything your wallet holds in Granary at a glance: wallet balances, Vault positions, and Index units.
        Read-only: deposit, withdraw, and claim from{" "}
        <Link href="/vaults" className="underline underline-offset-4">
          My Vaults
        </Link>
        .
      </PageHeader>

      {!isConnected ? (
        <ConnectPrompt body="Connect to see your wallet balances, every Vault position and your Index units in one place. Read-only." />
      ) : (
        <>
          <section aria-label="Totals" className="mt-6 grid grid-cols-2 gap-3 lg:grid-cols-3">
            <StatTile
              label="ETH in Vaults"
              value={vaultsLoading ? "…" : `${formatAmount(principalTotals.eth, 18)} ETH`}
              hint="Principal held across your ETH Vaults"
            />
            <StatTile
              label="USDG in Vaults"
              value={vaultsLoading ? "…" : `${formatAmount(principalTotals.usdg, 6)} USDG`}
              hint="Principal held across your USDG Vaults"
            />
            <StatTile
              label="Claimable yield (ETH)"
              value={vaultsLoading ? "…" : `${formatAmount(yieldTotals.eth, 18)} ETH`}
              hint="Credited and ready to claim"
            />
            <StatTile
              label="Claimable yield (USDG)"
              value={vaultsLoading ? "…" : `${formatAmount(yieldTotals.usdg, 6)} USDG`}
              hint="Credited and ready to claim"
            />
            <StatTile
              label="Unrealised earnings (ETH)"
              value={vaultsLoading ? "…" : `${formatAmount(unrealisedTotals.eth, 18)} ETH`}
              hint="Earning inside strategies, not yet harvested"
            />
            <StatTile
              label="Unrealised earnings (USDG)"
              value={vaultsLoading ? "…" : `${formatAmount(unrealisedTotals.usdg, 6)} USDG`}
              hint="Earning inside strategies, not yet harvested"
            />
          </section>

          <section aria-label="Wallet balances" className="mt-8">
            <h2 className="font-display text-2xl font-semibold">Wallet</h2>
            <div className="card mt-3 space-y-2 p-5 text-sm">
              <div className="flex flex-wrap justify-between gap-2">
                <span className="text-muted">Address</span>
                {account && <AddressLink address={account} />}
              </div>
              <div className="flex flex-wrap justify-between gap-2">
                <span className="text-muted">ETH</span>
                <span className="font-mono">
                  {ethBalance.data ? `${formatAmount(ethBalance.data.value, 18)} ETH` : "…"}
                </span>
              </div>
              <div className="flex flex-wrap justify-between gap-2">
                <span className="text-muted">USDG</span>
                <span className="font-mono">
                  {usdgBalance.data !== undefined ? `${formatAmount(usdgBalance.data, 6)} USDG` : "…"}
                </span>
              </div>
            </div>
          </section>

          <section aria-label="Your Vaults" className="mt-10">
            <div className="flex flex-wrap items-end justify-between gap-3">
              <h2 className="font-display text-2xl font-semibold">Your Vaults</h2>
              <Link href="/vaults" className="btn-secondary">
                Manage in My Vaults
              </Link>
            </div>
            {vaultsLoading ? (
              <p className="mt-4 text-sm text-muted">Loading your Vaults…</p>
            ) : silos.error ? (
              <p className="mt-4 rounded-xl border border-barn/50 bg-barn/10 px-4 py-3 text-sm" role="alert">
                Could not load your Vaults. Check your connection and try again.
              </p>
            ) : vaults.length === 0 ? (
              <p className="mt-4 text-sm text-muted">
                You have no Vaults yet.{" "}
                <Link href="/create" className="font-medium underline">
                  Create your first Vault
                </Link>
                .
              </p>
            ) : (
              <div className="mt-4 space-y-3">
                {vaults.map((vault) => {
                  const asset = assetByAddress(vault.asset);
                  const decimals = asset?.decimals ?? 18;
                  const symbol = asset?.symbol ?? "TOKEN";
                  return (
                    <article key={vault.address} className="card p-5">
                      <div className="flex flex-wrap items-start justify-between gap-3">
                        <div>
                          <h3 className="font-display text-lg font-semibold">
                            {symbol} Vault <span className="text-base font-medium text-muted">· {profileLabel(vault.profileId)}</span>
                          </h3>
                          <p className="mt-0.5 font-mono text-xs text-muted">{vault.address}</p>
                        </div>
                      </div>
                      <dl className="mt-4 grid grid-cols-2 gap-3 text-sm sm:grid-cols-5">
                        <div>
                          <dt className="text-muted">Principal</dt>
                          <dd className="font-mono font-semibold">
                            {formatAmount(vault.principal, decimals)} {symbol}
                          </dd>
                        </div>
                        <div>
                          <dt className="text-muted">Deployed</dt>
                          <dd className="font-mono font-semibold">
                            {formatAmount(vault.deployed, decimals)} {symbol}
                          </dd>
                        </div>
                        <div>
                          <dt className="text-muted">Withdrawable now</dt>
                          <dd className="font-mono font-semibold">
                            {formatAmount(maxWithdrawable(vault.principal, vault.deployed, vault.deployCapBps), decimals)} {symbol}
                          </dd>
                        </div>
                        <div>
                          <dt className="text-muted">Claimable yield</dt>
                          <dd className="font-mono font-semibold">
                            {formatAmount(vault.creditedYield, decimals)} {symbol}
                          </dd>
                        </div>
                        <div>
                          <dt className="text-muted">Unrealised earnings</dt>
                          <UnrealisedCell
                            silo={vault.address}
                            count={vault.strategiesUsedCount}
                            decimals={decimals}
                            symbol={symbol}
                            onValue={reportUnrealised}
                          />
                        </div>
                      </dl>
                    </article>
                  );
                })}
              </div>
            )}
          </section>

          <section aria-label="Your Indexes" className="mt-10">
            <div className="flex flex-wrap items-end justify-between gap-3">
              <h2 className="font-display text-2xl font-semibold">Your Indexes</h2>
              <Link href="/indexes" className="btn-secondary">
                Browse Indexes
              </Link>
            </div>
            {holdingsLoading ? (
              <p className="mt-4 text-sm text-muted">Loading your Index units…</p>
            ) : holdings.length === 0 ? (
              <p className="mt-4 text-sm text-muted">
                You hold no Index units yet. Bundle constituents into an Index to get started.
              </p>
            ) : (
              <div className="mt-4 space-y-3">
                {holdings.map((holding) => (
                  <article key={holding.address} className="card flex flex-wrap items-baseline justify-between gap-2 p-5">
                    <div>
                      <h3 className="font-display text-lg font-semibold">
                        {holding.name} <span className="text-muted">({holding.symbol})</span>
                      </h3>
                      <p className="mt-0.5 font-mono text-xs text-muted">{holding.address}</p>
                    </div>
                    <p className="font-mono font-semibold">{formatAmount(holding.balance, 18)} units</p>
                  </article>
                ))}
              </div>
            )}
          </section>
        </>
      )}
    </div>
  );
}
