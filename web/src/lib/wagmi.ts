import { getDefaultConfig } from "@rainbow-me/rainbowkit";
import { fallback, http } from "wagmi";

import { robinhoodChain, walletConnectProjectId } from "./config";

export const wagmiConfig = getDefaultConfig({
  appName: "Granary",
  projectId: walletConnectProjectId || "granary-local-development",
  chains: [robinhoodChain],
  transports: {
    // Public Robinhood RPC first, dRPC public endpoint as fallback.
    [robinhoodChain.id]: fallback([
      http(),
      http("https://robinhood.drpc.org"),
    ]),
  },
  ssr: true,
});
