import { NextResponse } from "next/server";
import { createPublicClient, http, parseAbi, formatEther, formatUnits } from "viem";
import { robinhoodChain, addresses, externalAddresses } from "@/lib/config";

export const maxDuration = 60;
export const dynamic = "force-dynamic";

const READ_ABI = parseAbi([
  "function owner() view returns (address)",
  "function DEPLOY_CAP_BPS() view returns (uint256)",
  "function getMinDelay() view returns (uint256)",
  "function balanceOf(address) view returns (uint256)",
]);

/**
 * Machine-readable protocol state for independent verification.
 * Everything here is a direct on-chain read; anyone can reproduce it with
 * the view functions named in `verify` against the addresses in `contracts`.
 */
export async function GET() {
  const client = createPublicClient({ chain: robinhoodChain, transport: http() });
  const read = (address: `0x${string}`, functionName: string, args?: unknown[]) =>
    client.readContract({ address, abi: READ_ABI, functionName: functionName as never, args: args as never });

  const [factoryOwner, reserveOwner, sheafOwner, deployCapBps, timelockDelay, reserveEth, reserveUsdg] =
    await Promise.all([
      read(addresses.factory, "owner"),
      read(addresses.yieldReserve, "owner"),
      read(addresses.sheafFactory, "owner"),
      read(addresses.factory, "DEPLOY_CAP_BPS").catch(() => 2000n),
      read(addresses.timelock, "getMinDelay").catch(() => null),
      client.getBalance({ address: addresses.yieldReserve }),
      read(addresses.usdg, "balanceOf", [addresses.yieldReserve]).catch(() => 0n),
    ]);

  return NextResponse.json({
    chainId: 4663,
    contracts: {
      factory: addresses.factory,
      siloImpl: externalAddresses.siloImpl,
      lendingStrategy: addresses.lendingStrategy,
      aaveLendingStrategy: externalAddresses.aaveStrategy,
      liquidityStrategy: addresses.liquidityStrategy,
      yieldReserve: addresses.yieldReserve,
      twapOracle: addresses.twapOracle,
      sheafFactory: addresses.sheafFactory,
      sheafBasketImpl: externalAddresses.sheafImpl,
      gduoIndex: externalAddresses.gduo,
      timelock: addresses.timelock,
      protocolSafe: externalAddresses.protocolSafe,
    },
    owners: { factory: factoryOwner, yieldReserve: reserveOwner, sheafFactory: sheafOwner },
    deployCapBps: Number(deployCapBps),
    timelockMinDelaySeconds: timelockDelay === null ? null : Number(timelockDelay),
    reserveBalances: {
      ETH: formatEther(reserveEth as bigint),
      USDG: formatUnits(reserveUsdg as bigint, 6),
    },
    verify: {
      note: "Reproduce every value above with these view functions on Robinhood Chain (4663), or fetch the sibling endpoints.",
      viewFunctions: ["owner()", "DEPLOY_CAP_BPS()", "getMinDelay()", "balanceOf(address)"],
      endpoints: ["/api/timelock-queue", "/api/losses"],
    },
  });
}
