"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { formatUnits, type Address } from "viem";
import { useAccount, useReadContracts, useWaitForTransactionReceipt, useWriteContract } from "wagmi";

import { AddressLink, TxStatus, type TxState } from "@/components/Common";
import { ProfileCard } from "@/components/ProfileCard";
import { SiloCard } from "@/components/SiloCard";
import { useLiveRates } from "@/hooks/useLiveRates";
import { useProtocolHealth } from "@/hooks/useProtocolHealth";
import { factoryAbi } from "@/lib/abis";
import { addresses, externalAddresses, isConfigured, PROFILE_COUNT, PROFILES, SILO_ASSETS } from "@/lib/config";
import { errorMessage, formatPct, formatSmall } from "@/lib/format";
import { effectiveApy, minDepositToEarn, strategyApy } from "@/lib/yield";
import { ConnectPrompt } from "@/components/ConnectPrompt";
import { PageHeader } from "@/components/PageHeader";

export default function CreateVaultPage() {
  const { address: account, isConnected } = useAccount();
  const { writeContractAsync, isPending: isWriting } = useWriteContract();
  const [assetIndex, setAssetIndex] = useState(0);
  const [profileId, setProfileId] = useState(0);
  const [tx, setTx] = useState<TxState>({ status: "idle" });
  const [createdSilo, setCreatedSilo] = useState<Address | undefined>();

  const asset = SILO_ASSETS[assetIndex];
  const rates = useLiveRates();
  const health = useProtocolHealth();
  const { apy: assetApy, live: apyLive } = strategyApy(asset.address, rates);
  const [calcInput, setCalcInput] = useState("");

  const factoryReads = useReadContracts({
    contracts: [
      { address: addresses.factory, abi: factoryAbi, functionName: "minDeposit", args: [asset.address] },
      { address: addresses.factory, abi: factoryAbi, functionName: "isAssetSupported", args: [asset.address] },
      { address: addresses.factory, abi: factoryAbi, functionName: "depositsPaused" },
      { address: addresses.factory, abi: factoryAbi, functionName: "DEPLOY_CAP_BPS" },
      { address: addresses.factory, abi: factoryAbi, functionName: "strategyMaxWeightBps", args: [profileId, asset.address.toLowerCase() === addresses.weth.toLowerCase() ? externalAddresses.aaveStrategy : addresses.lendingStrategy] },
    ],
    query: { enabled: isConfigured },
  });

  const readValue = <T,>(index: number): T | undefined => {
    const item = factoryReads.data?.[index];
    return item?.status === "success" ? (item.result as T) : undefined;
  };

  const minDeposit = readValue<bigint>(0);
  const assetSupported = readValue<boolean>(1);
  const depositsPaused = readValue<boolean>(2);
  const deployCapBps = readValue<number>(3);
  const selectedWeight = readValue<number>(4);
  const selectedApy = selectedWeight !== undefined ? effectiveApy(assetApy, selectedWeight, deployCapBps ?? 2000) : undefined;
  const calcAmount = Number(calcInput.trim().replace(",", "."));
  const calcValid = Number.isFinite(calcAmount) && calcAmount > 0;
  const calcYearly = selectedApy !== undefined && calcValid ? calcAmount * selectedApy : undefined;
  const minDepositUnits = minDeposit !== undefined ? Number(formatUnits(minDeposit, asset.decimals)) : undefined;
  const calcBelowMin = calcValid && minDepositUnits !== undefined && calcAmount < minDepositUnits;
  // Below this deposit the executor's gas guard never deploys, so the Vault earns 0%.
  const earnFrom = selectedWeight !== undefined ? minDepositToEarn(asset.address, selectedWeight, deployCapBps ?? 2000) : undefined;
  const earnFromUnits = earnFrom !== undefined ? Number(formatUnits(earnFrom, asset.decimals)) : undefined;
  const calcTooSmall = calcValid && !calcBelowMin && earnFromUnits !== undefined && calcAmount < earnFromUnits;
  const profileName = PROFILES[profileId]?.name ?? `Profile ${profileId}`;
  const amountDigits = asset.native ? 6 : 2;

  const lastHash = tx.status === "submitted" ? (tx.hash as `0x${string}`) : undefined;
  const receipt = useWaitForTransactionReceipt({
    hash: lastHash,
    query: { enabled: tx.status === "submitted" },
  });

  useEffect(() => {
    if (tx.status !== "submitted") return;
    if (receipt.isSuccess && receipt.data) {
      // SiloCreated(owner, silo, asset, ...) — silo is the second indexed topic.
      const log = receipt.data.logs.find(
        (entry) => entry.address.toLowerCase() === addresses.factory.toLowerCase() && entry.topics.length >= 3,
      );
      if (log?.topics[2]) {
        setCreatedSilo(`0x${log.topics[2].slice(-40)}` as Address);
      }
      setTx({ status: "success", hash: tx.hash, message: "Vault created." });
    }
    if (receipt.isError) {
      setTx({ status: "error", message: "The transaction failed on chain." });
    }
  }, [tx, receipt.isSuccess, receipt.isError, receipt.data]);

  const busy = isWriting || tx.status === "pending" || tx.status === "submitted";

  async function handleCreate() {
    if (!account) return;
    setCreatedSilo(undefined);
    setTx({ status: "pending", message: "Confirm the Vault creation in your wallet…" });
    try {
      const hash = await writeContractAsync({
        address: addresses.factory,
        abi: factoryAbi,
        functionName: "createSilo",
        args: [asset.address, profileId],
      });
      setTx({ status: "submitted", hash, message: "Transaction submitted. Waiting for confirmation…" });
    } catch (error) {
      setTx({ status: "error", message: errorMessage(error) });
    }
  }

  return (
    <div className="mx-auto max-w-2xl">
      <PageHeader section="Vaults" title="Create a Vault" mark="seedling">
        Your vault, your keys. Pick a deposit asset and a profile. Profiles differ only in their approved
        strategies and per-strategy weight limits, under one protocol-wide hard cap of 20% of principal deployed
        in total. Saver caps at 10% deployed in total and Steady at 16%; Max Yield can place the full 20% in a
        single strategy. Connect your wallet to see each profile&apos;s live weights.
      </PageHeader>

      {!isConnected ? (
        <ConnectPrompt narrow body="Connect to pick a deposit asset and a profile, see each profile's live weights, and open your Vault in one transaction." />
      ) : (
        <div className="card mt-6 p-6">
          <fieldset>
            <legend className="label">Deposit asset</legend>
            <div className="grid grid-cols-2 gap-2">
              {SILO_ASSETS.map((option, index) => (
                <button
                  key={option.symbol}
                  type="button"
                  aria-pressed={assetIndex === index}
                  onClick={() => setAssetIndex(index)}
                  className={`rounded-xl border px-4 py-3 text-left transition ${
                    assetIndex === index ? "border-wheat bg-wheat/20" : "border-line hover:border-wheat"
                  }`}
                >
                  <span className="block font-display text-lg font-semibold">{option.symbol}</span>
                  <span className="block text-xs text-muted">{option.name}</span>
                </button>
              ))}
            </div>
          </fieldset>

          <fieldset className="mt-6">
            <legend className="label">Profile</legend>
            <div className="space-y-2.5" role="radiogroup" aria-label="Profile">
              {Array.from({ length: PROFILE_COUNT }, (_, index) => (
                <ProfileCard
                  key={index}
                  profileId={index}
                  selected={profileId === index}
                  onSelect={() => setProfileId(index)}
                  deployCapBps={deployCapBps}
                  asset={asset.address}
                  strategyApyValue={assetApy}
                />
              ))}
            </div>
            <p className="mt-3 text-xs text-muted">
              Est. APY is on your whole deposit: the strategy rate ({assetApy !== undefined ? `${formatPct(assetApy)}${apyLive ? " live" : ", last measured"}` : "loading"}) times the share a
              profile may deploy. The rest stays idle so you can always withdraw it. Yield is variable and never guaranteed.
            </p>
          </fieldset>

          <div className="mt-5 rounded-xl border border-line/70 bg-bg/60 p-4">
            <label className="label" htmlFor="calc">
              What would I earn?
            </label>
            <div className="flex items-center gap-2">
              <input
                id="calc"
                className="input"
                inputMode="decimal"
                placeholder={`Amount in ${asset.symbol}`}
                value={calcInput}
                onChange={(event) => setCalcInput(event.target.value)}
              />
              <span className="shrink-0 font-mono text-sm text-muted">{asset.symbol}</span>
            </div>
            <p className="mt-2 text-sm">
              {calcBelowMin ? (
                <span className="text-barn">
                  Below the minimum deposit of {formatSmall(minDepositUnits ?? 0)} {asset.symbol}.
                </span>
              ) : calcTooSmall ? (
                <>
                  <span className="font-mono font-semibold">0 {asset.symbol}</span> for now: at this size the executor
                  does not deploy (gas would cost more than the yield), so the Vault stays idle and earns 0% until it
                  holds about {formatSmall(earnFromUnits ?? 0, amountDigits)} {asset.symbol} on {profileName}. Your funds
                  stay fully withdrawable.
                </>
              ) : calcYearly !== undefined ? (
                <>
                  ≈ <span className="font-mono font-semibold">{formatSmall(calcYearly, amountDigits)} {asset.symbol}</span> per year
                  {" "}(≈ {formatSmall(calcYearly / 12, amountDigits)} per month) at today&apos;s rate on {profileName}
                  {" "}({selectedApy !== undefined ? formatPct(selectedApy) : "…"} est. APY on the whole Vault).
                </>
              ) : (
                <span className="text-muted">Enter an amount to see a realistic estimate for the selected profile.</span>
              )}
            </p>
            {health.executorEverActive === false && (
              <p className="mt-2 text-xs text-barn">
                Note: the protocol executor has not started deploying yet, so new Vaults earn 0% until it does.
              </p>
            )}
          </div>

          <dl className="mt-5 space-y-1.5 text-sm">
            <div className="flex justify-between gap-4">
              <dt className="text-muted">Minimum deposit</dt>
              <dd className="font-mono">
                {minDeposit !== undefined ? `${formatUnits(minDeposit, asset.decimals)} ${asset.symbol}` : "…"}
              </dd>
            </div>
          </dl>

          {assetSupported === false && (
            <p className="mt-4 rounded-xl border border-barn/50 bg-barn/10 px-3 py-2 text-sm" role="alert">
              This asset is not currently supported for new Vaults.
            </p>
          )}
          {depositsPaused && (
            <p className="mt-4 rounded-xl border border-barn/50 bg-barn/10 px-3 py-2 text-sm" role="alert">
              New deposits are currently paused. You can still create a Vault, but deposits will wait until the pause
              lifts.
            </p>
          )}

          <button
            type="button"
            className="btn-primary mt-6 w-full"
            disabled={busy || assetSupported === false}
            onClick={handleCreate}
          >
            {busy ? "Creating…" : `Create ${asset.symbol} Vault`}
          </button>

          <TxStatus state={tx} />

          {createdSilo && (
            <p className="mt-3 text-sm">
              Your new Vault: <AddressLink address={createdSilo} /> · deposit right below, or manage it later in{" "}
              <Link href="/vaults" className="font-medium underline">
                My Vaults
              </Link>
              .
            </p>
          )}
        </div>
      )}

      {createdSilo && (
        <div className="mt-6">
          <SiloCard
            silo={createdSilo}
            executorEverActive={health.executorEverActive}
            bonusFunded={health.bonusFunded}
            depositsPaused={health.depositsPaused}
          />
        </div>
      )}
    </div>
  );
}
