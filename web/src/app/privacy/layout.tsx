import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "Privacy Policy",
  description: "What data the Granary website collects, and what it does not.",
};

export default function Layout({ children }: { children: ReactNode }) {
  return <>{children}</>;
}
