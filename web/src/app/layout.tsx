import type { Metadata, Viewport } from "next";
import { IBM_Plex_Mono, Schibsted_Grotesk } from "next/font/google";
import type { ReactNode } from "react";

import { Footer } from "@/components/Common";
import { Header } from "@/components/Header";
import { ConfigNotice, NetworkGuard } from "@/components/Notices";
import { WindBackground } from "@/components/WindBackground";

import "./globals.css";
import { Providers } from "./providers";

// One characterful grotesk for headings and text, and a plain mono for numbers and addresses.
const sans = Schibsted_Grotesk({ subsets: ["latin"], variable: "--font-sans", display: "swap" });
const mono = IBM_Plex_Mono({ subsets: ["latin"], weight: ["400", "500", "600"], variable: "--font-mono", display: "swap" });

export const metadata: Metadata = {
  metadataBase: new URL("https://www.usegranary.app"),
  title: { default: "Granary", template: "%s · Granary" },
  description:
    "Non-custodial yield and stock-index infrastructure on Robinhood Chain. One isolated Vault per depositor. Deposit. Earn. Withdraw anytime.",
  icons: { icon: "/icon.svg" },
  openGraph: {
    title: "Granary",
    description: "Non-custodial yield and stock-index infrastructure on Robinhood Chain. Deposit. Earn. Withdraw anytime.",
    siteName: "Granary",
    type: "website",
    images: [{ url: "/og-v4.png", width: 1200, height: 630, alt: "Granary: Deposit. Earn. Withdraw anytime." }],
  },
  twitter: {
    card: "summary_large_image",
    title: "Granary",
    description: "Non-custodial yield and stock-index infrastructure on Robinhood Chain. Deposit. Earn. Withdraw anytime.",
    images: ["/og-v4.png"],
  },
};

export const viewport: Viewport = {
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#F6EFE1" },
    { media: "(prefers-color-scheme: dark)", color: "#261B14" },
  ],
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en" suppressHydrationWarning className={`${sans.variable} ${mono.variable}`}>
      <head>
        {/* Apply the stored theme (or the device setting) before first paint. */}
        <script
          dangerouslySetInnerHTML={{
            __html:
              '(function(){try{var t=localStorage.getItem("granary-theme");var d=t?t==="dark":window.matchMedia("(prefers-color-scheme: dark)").matches;document.documentElement.classList.add(d?"dark":"light");}catch(e){}})();',
          }}
        />
      </head>
      <body>
        <a
          href="#main"
          className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-50 focus:rounded-lg focus:bg-wheat focus:px-3 focus:py-2 focus:text-loam"
        >
          Skip to content
        </a>
        <WindBackground />
        <Providers>
          <Header />
          <ConfigNotice />
          <NetworkGuard />
          <main id="main" className="mx-auto max-w-6xl px-4 py-8">
            {children}
          </main>
          <Footer />
        </Providers>
      </body>
    </html>
  );
}
