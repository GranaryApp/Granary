"use client";

import { ConnectButton } from "@rainbow-me/rainbowkit";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useRef, useState } from "react";

import { NAV_GROUPS, type NavGroup } from "@/lib/nav";

import { Logo } from "./Logo";
import { ThemeToggle } from "./ThemeToggle";

function Chevron({ open }: { open: boolean }) {
  return (
    <svg
      width="14"
      height="14"
      viewBox="0 0 14 14"
      aria-hidden="true"
      className={`transition-transform duration-200 ${open ? "rotate-180" : ""}`}
    >
      <path d="M3 5.5l4 4 4-4" stroke="currentColor" strokeWidth="1.6" fill="none" strokeLinecap="round" />
    </svg>
  );
}

function isActive(pathname: string, href: string) {
  const path = href.split("#")[0];
  return path !== "/" && (pathname === path || pathname.startsWith(`${path}/`));
}

/** Desktop dropdown for one nav group. A single-item group renders as a plain link. */
function DesktopGroup({
  group,
  pathname,
  open,
  onToggle,
  onClose,
}: {
  group: NavGroup;
  pathname: string;
  open: boolean;
  onToggle: () => void;
  onClose: () => void;
}) {
  const active = group.items.some((item) => isActive(pathname, item.href));
  const base = `relative flex items-center gap-1 rounded-lg px-3 py-2 text-sm font-medium transition ${
    active
      ? "text-fg after:absolute after:inset-x-3 after:-bottom-[13px] after:h-0.5 after:bg-barn dark:after:bg-wheat"
      : "text-muted hover:text-fg"
  }`;

  if (group.items.length === 1) {
    const item = group.items[0];
    return (
      <Link href={item.href} className={base} aria-current={active ? "page" : undefined}>
        {group.label}
      </Link>
    );
  }

  return (
    <div className="relative">
      <button type="button" className={base} aria-expanded={open} onClick={onToggle}>
        {group.label}
        <Chevron open={open} />
      </button>
      {open && (
        <div className="absolute left-0 top-full z-40 mt-2 w-80 rounded-lg border border-line bg-card p-2 shadow-md">
          {group.items.map((item) => (
            <Link
              key={item.href}
              href={item.href}
              onClick={onClose}
              className="block rounded-md px-3 py-2.5 transition hover:bg-fg/5"
            >
              <span className="block text-sm font-semibold text-fg">{item.label}</span>
              <span className="mt-0.5 block text-xs text-muted">{item.description}</span>
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}

export function Header() {
  const pathname = usePathname();
  const [mobileOpen, setMobileOpen] = useState(false);
  const [desktopOpen, setDesktopOpen] = useState<string | null>(null);
  const [collapsed, setCollapsed] = useState<Record<string, boolean>>({});
  const navRef = useRef<HTMLElement>(null);

  // Close every menu on navigation.
  useEffect(() => {
    setMobileOpen(false);
    setDesktopOpen(null);
  }, [pathname]);

  // Close the desktop dropdown on outside click or Escape.
  useEffect(() => {
    if (!desktopOpen && !mobileOpen) return;
    const onClick = (event: MouseEvent) => {
      if (navRef.current && !navRef.current.contains(event.target as Node)) setDesktopOpen(null);
    };
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setDesktopOpen(null);
        setMobileOpen(false);
      }
    };
    document.addEventListener("mousedown", onClick);
    document.addEventListener("keydown", onKey);
    return () => {
      document.removeEventListener("mousedown", onClick);
      document.removeEventListener("keydown", onKey);
    };
  }, [desktopOpen, mobileOpen]);

  // Lock page scroll while the mobile menu covers the screen.
  useEffect(() => {
    document.body.style.overflow = mobileOpen ? "hidden" : "";
    return () => {
      document.body.style.overflow = "";
    };
  }, [mobileOpen]);

  return (
    <>
    <header className="sticky top-0 z-30 border-b border-line bg-bg">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between gap-4 px-4">
        <Link href="/" className="flex items-center gap-2" aria-label="Granary home">
          <Logo />
          <span className="font-display text-xl font-semibold">Granary</span>
        </Link>

        <nav ref={navRef} className="hidden items-center gap-1 md:flex" aria-label="Main">
          {NAV_GROUPS.map((group) => (
            <DesktopGroup
              key={group.label}
              group={group}
              pathname={pathname}
              open={desktopOpen === group.label}
              onToggle={() => setDesktopOpen((value) => (value === group.label ? null : group.label))}
              onClose={() => setDesktopOpen(null)}
            />
          ))}
        </nav>

        <div className="flex items-center gap-2">
          <ThemeToggle />
          <ConnectButton.Custom>
            {({ account, chain, openAccountModal, openChainModal, openConnectModal, mounted }) => {
              const ready = mounted;
              const connected = ready && account && chain;
              if (!ready) {
                return <div aria-hidden="true" className="h-9 w-24" />;
              }
              if (!connected) {
                return (
                  <button
                    type="button"
                    onClick={openConnectModal}
                    className="whitespace-nowrap rounded-md bg-barn px-3.5 py-2 text-sm font-semibold text-oat transition hover:bg-barn-600"
                  >
                    Connect Wallet
                  </button>
                );
              }
              if (chain.unsupported) {
                return (
                  <button
                    type="button"
                    onClick={openChainModal}
                    className="whitespace-nowrap rounded-md bg-barn px-3.5 py-2 text-sm font-semibold text-oat transition hover:bg-barn-600"
                  >
                    Wrong network
                  </button>
                );
              }
              return (
                <div className="flex items-center gap-1.5">
                  <button
                    type="button"
                    onClick={openChainModal}
                    aria-label={`Connected to ${chain.name ?? "network"}. Switch network`}
                    title={`Connected to ${chain.name ?? "network"}`}
                    className="flex h-9 w-6 items-center justify-center"
                  >
                    <span className="inline-flex h-2 w-2 rounded-full bg-sage" />
                  </button>
                  <button
                    type="button"
                    onClick={openAccountModal}
                    className="whitespace-nowrap rounded-md border border-line bg-card px-3 py-2 font-mono text-sm font-medium transition hover:border-wheat"
                  >
                    {account.displayName}
                  </button>
                </div>
              );
            }}
          </ConnectButton.Custom>
          <button
            type="button"
            className="flex h-10 w-10 items-center justify-center rounded-xl text-fg transition hover:bg-wheat/15 md:hidden"
            aria-expanded={mobileOpen}
            aria-controls="mobile-nav"
            aria-label={mobileOpen ? "Close menu" : "Open menu"}
            onClick={() => setMobileOpen((value) => !value)}
          >
            <svg width="22" height="22" viewBox="0 0 22 22" aria-hidden="true">
              <path
                d={mobileOpen ? "M5 5l12 12M17 5L5 17" : "M3 8h16M3 14h16"}
                stroke="currentColor"
                strokeWidth="1.8"
                strokeLinecap="round"
              />
            </svg>
          </button>
        </div>
      </div>
    </header>

    {/* Mobile menu lives outside <header>: the header's backdrop-blur would
        otherwise become the containing block and collapse this fixed panel. */}
    {mobileOpen && (
        <nav
          id="mobile-nav"
          aria-label="Mobile"
          className="fixed inset-x-0 bottom-0 top-16 z-40 overflow-y-auto bg-bg px-5 pb-10 pt-4 md:hidden"
        >
          {NAV_GROUPS.map((group) => {
            const isCollapsed = collapsed[group.label] ?? false;
            return (
              <section key={group.label} className="border-b border-line/70 py-3 last:border-0">
                <button
                  type="button"
                  className="flex w-full items-center gap-2 py-2 text-left font-display text-lg font-semibold"
                  aria-expanded={!isCollapsed}
                  onClick={() => setCollapsed((value) => ({ ...value, [group.label]: !isCollapsed }))}
                >
                  {group.label}
                  <Chevron open={!isCollapsed} />
                </button>
                {!isCollapsed && (
                  <ul className="mt-1 space-y-1">
                    {group.items.map((item) => {
                      const active = isActive(pathname, item.href);
                      return (
                        <li key={item.href}>
                          <Link
                            href={item.href}
                            onClick={() => setMobileOpen(false)}
                            aria-current={active ? "page" : undefined}
                            className={`block rounded-xl px-3 py-3 transition hover:bg-wheat/15 ${
                              active ? "bg-wheat/20" : ""
                            }`}
                          >
                            <span className="block font-semibold text-fg">{item.label}</span>
                            <span className="mt-0.5 block text-sm text-muted">{item.description}</span>
                          </Link>
                        </li>
                      );
                    })}
                  </ul>
                )}
              </section>
            );
          })}
        </nav>
      )}
    </>
  );
}
