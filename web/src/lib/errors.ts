import { BaseError, ContractFunctionRevertedError, UserRejectedRequestError } from "viem";

/** Plain-language explanations for every Granary custom error a user can hit. */
const FRIENDLY: Record<string, string> = {
  ZeroAmount: "Enter an amount greater than zero.",
  NotOwner: "Only the wallet that owns this Vault can do this. Switch to the owner wallet.",
  NotOwnerOrExecutor: "Only the Vault owner or the protocol executor can do this.",
  NotExecutor: "Only the protocol executor can deploy funds into strategies.",
  DepositsPaused: "New deposits are paused by the guardian right now. Withdrawals still work.",
  BelowMinimum: "This deposit is below the Vault minimum.",
  AboveSiloCap: "This deposit would take the Vault above its per-Vault cap.",
  AboveGlobalCap: "This deposit would take the protocol above its global cap for this asset.",
  ExceedsFree: "That is more than the free (undeployed) balance. Recall deployed funds first, or use Max.",
  WithdrawBreachesCap:
    "Part of this Vault is deployed, so withdrawing that much would push the deployed share above the cap. Use Max for the amount you can take now, or Recall & withdraw to take everything.",
  ExceedsCap: "That would deploy more than the Vault's deploy cap.",
  ExceedsStrategyWeight: "That would exceed this profile's limit for the strategy.",
  StrategyNotApproved: "This strategy is not approved for the Vault's risk profile.",
  ExceedsDeployed: "That is more than is deployed in this strategy.",
  NotNativeSilo: "This Vault holds a token, not native ETH.",
  ReserveNotSet: "The bonus reserve is not configured yet.",
  NoYield: "There is no credited bonus yield to claim yet.",
  ClaimTooEarly: "Your claim schedule does not allow a claim yet. Change it to Manual to claim now.",
  EthSendFailed: "Sending ETH to your wallet failed. If you use a smart-contract wallet, check that it accepts ETH.",
  AssetNotSupported: "This asset is not supported for new Vaults.",
  InvalidProfile: "That risk profile does not exist.",
  SafeERC20FailedOperation: "The token transfer failed. Check your balance and approval.",
};

/** Name of the custom error inside a viem error, if any. */
export function revertName(error: unknown): string | undefined {
  if (error instanceof BaseError) {
    const reverted = error.walk((e) => e instanceof ContractFunctionRevertedError);
    if (reverted instanceof ContractFunctionRevertedError) return reverted.data?.errorName;
  }
  return undefined;
}

/** True when the user closed or rejected the wallet prompt. */
export function isUserRejection(error: unknown): boolean {
  if (error instanceof BaseError) {
    return Boolean(error.walk((e) => e instanceof UserRejectedRequestError));
  }
  const message = (error as { message?: string } | null)?.message ?? "";
  return /user (rejected|denied)|rejected the request/i.test(message);
}

/** Best readable message for a wallet, simulation, or on-chain error. */
export function friendlyError(error: unknown): string {
  if (isUserRejection(error)) return "You cancelled the request in your wallet.";
  const name = revertName(error);
  if (name && FRIENDLY[name]) return FRIENDLY[name];
  if (name) return `The contract rejected this (${name}).`;
  if (error && typeof error === "object") {
    const candidate = error as { shortMessage?: unknown; message?: unknown };
    if (typeof candidate.shortMessage === "string") {
      if (/insufficient funds/i.test(candidate.shortMessage)) return "Not enough ETH in your wallet to pay for gas.";
      return candidate.shortMessage;
    }
    if (typeof candidate.message === "string") return candidate.message.split("\n")[0] ?? "Something went wrong.";
  }
  return "Something went wrong.";
}
