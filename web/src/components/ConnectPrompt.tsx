"use client";

import { ConnectButton } from "@rainbow-me/rainbowkit";
import Link from "next/link";

import { robinhoodChain } from "@/lib/config";

import { LockedDoorSketch } from "./Sketches";

const FACTS = [
  ["Your keys", "Only the connected wallet can deposit, withdraw or claim."],
  ["Nothing moves yet", "Connecting only reads your address. Every transaction asks you first."],
  ["On chain", `Granary runs on ${robinhoodChain.name}; your wallet can switch with one click.`],
] as const;

/**
 * Shown wherever a page needs a wallet: a locked barn door (the key swings beside it), what the page will
 * show once connected, and the three things people usually want to know before they connect.
 */
export function ConnectPrompt({
  title = "Connect your wallet",
  body,
  className = "mt-6",
  learnHref = "/docs#how-it-works",
  learnLabel = "How Vaults work",
  narrow = false,
}: {
  title?: string;
  body: string;
  className?: string;
  learnHref?: string;
  learnLabel?: string;
  /** Stack the drawing above the text, for pages with a narrow content column. */
  narrow?: boolean;
}) {
  return (
    <section className={`card overflow-hidden ${className}`} aria-label={title}>
      <div className={narrow ? "grid" : "grid md:grid-cols-[18rem_1fr]"}>
        <div
          className={`flex items-center justify-center border-b border-line bg-bg/60 px-6 pt-6 ${
            narrow ? "" : "md:border-b-0 md:border-r md:pb-6"
          }`}
        >
          <LockedDoorSketch className={narrow ? "h-48 w-56 text-fg" : "h-52 w-60 text-fg md:h-64 md:w-full"} />
        </div>
        <div className="p-6 sm:p-8">
          <h2 className="font-display text-2xl font-semibold">{title}</h2>
          <p className="mt-2 max-w-md text-muted">{body}</p>

          <ConnectButton.Custom>
            {({ openConnectModal, mounted }) => (
              <div className="mt-6 flex flex-wrap items-center gap-x-5 gap-y-3">
                <button type="button" className="btn-primary px-6 py-3 text-base" onClick={openConnectModal} disabled={!mounted}>
                  Connect wallet
                </button>
                <Link href={learnHref} className="text-sm text-muted underline underline-offset-4 hover:text-fg">
                  {learnLabel}
                </Link>
              </div>
            )}
          </ConnectButton.Custom>

          <dl className="mt-8 grid gap-4 border-t border-line pt-5 text-sm sm:grid-cols-3">
            {FACTS.map(([term, detail]) => (
              <div key={term}>
                <dt className="font-semibold">{term}</dt>
                <dd className="mt-1 text-muted">{detail}</dd>
              </div>
            ))}
          </dl>
        </div>
      </div>
    </section>
  );
}
