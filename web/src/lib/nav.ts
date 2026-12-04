import { links } from "./config";

export interface NavItem {
  href: string;
  label: string;
  description: string;
  external?: boolean;
}

export interface NavGroup {
  label: string;
  items: NavItem[];
}

/** Grouped navigation shared by the header menu and the footer. */
export const NAV_GROUPS: NavGroup[] = [
  {
    label: "Vaults",
    items: [
      { href: "/create", label: "Create a Vault", description: "Open an isolated Vault in one transaction" },
      { href: "/vaults", label: "My Vaults", description: "Deposit, withdraw, recall and claim" },
      { href: "/portfolio", label: "Portfolio", description: "Everything your wallet holds in Granary" },
    ],
  },
  {
    label: "Indexes",
    items: [
      { href: "/indexes", label: "Explore Indexes", description: "Bundle Stock Tokens into fully backed Indexes" },
    ],
  },
  {
    label: "Learn",
    items: [
      { href: "/about", label: "About", description: "What the contracts guarantee, with live settings" },
      { href: "/docs", label: "Documentation", description: "Vaults, strategies, fees and how it all works" },
      { href: "/docs#contracts", label: "Contracts", description: "Every address, verified on Sourcify" },
      { href: "/docs#security", label: "Security model", description: "What is enforced on chain, and the limits" },
    ],
  },
];

/** Footer columns. Community links appear only when their env values are set. */
export function footerColumns(): NavGroup[] {
  const community: NavItem[] = [];
  if (links.github) community.push({ href: links.github, label: "GitHub", description: "", external: true });
  if (links.x) community.push({ href: links.x, label: "X", description: "", external: true });

  const columns: NavGroup[] = [
    {
      label: "Protocol",
      items: [
        { href: "/create", label: "Create a Vault", description: "" },
        { href: "/vaults", label: "My Vaults", description: "" },
        { href: "/indexes", label: "Indexes", description: "" },
        { href: "/portfolio", label: "Portfolio", description: "" },
      ],
    },
    {
      label: "Learn",
      items: [
        { href: "/about", label: "About", description: "" },
        { href: "/docs", label: "Documentation", description: "" },
        { href: "/docs#how-it-works", label: "How it works", description: "" },
        { href: "/docs#faq", label: "FAQ", description: "" },
      ],
    },
    {
      label: "Security",
      items: [
        { href: "/docs#contracts", label: "Contracts", description: "" },
        { href: "/docs#security", label: "Security model", description: "" },
        { href: "/about", label: "Live settings", description: "" },
        { href: "/security", label: "Bug bounty", description: "" },
      ],
    },
    {
      label: "Legal",
      items: [
        { href: "/terms", label: "Terms of Use", description: "" },
        { href: "/privacy", label: "Privacy Policy", description: "" },
      ],
    },
  ];
  if (community.length > 0) columns.push({ label: "Community", items: community });
  return columns;
}
