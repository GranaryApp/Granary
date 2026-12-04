import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "Terms of Use",
  description: "The terms that apply when you use the Granary website and smart contracts.",
};

export default function Layout({ children }: { children: ReactNode }) {
  return <>{children}</>;
}
