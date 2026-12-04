import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "Security and Bug Bounty",
  description: "How to report a vulnerability in Granary, what is in scope, and how reports are handled.",
};

export default function Layout({ children }: { children: ReactNode }) {
  return <>{children}</>;
}
