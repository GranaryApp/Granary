import type { ReactNode } from "react";

import { LedgerSketch, SeasonSketch, SiloTrioSketch } from "./Sketches";

export type PageMark = "seedling" | "sun" | "sheaf" | "bundle" | "silos" | "ledger";

function Mark({ kind }: { kind: PageMark }) {
  const cls = "h-28 w-32 text-fg lg:h-32 lg:w-36";
  if (kind === "silos") return <SiloTrioSketch className={cls} />;
  if (kind === "ledger") return <LedgerSketch className={cls} />;
  const index = { seedling: 0, sun: 1, sheaf: 2, bundle: 3 }[kind];
  return <SeasonSketch index={index} className={cls} />;
}

/**
 * The top of every inner page: a small section label, the title, the lead paragraph and a pen drawing that
 * says what the page is about. Ends on a rule so the content below starts on a clean line.
 */
export function PageHeader({
  section,
  title,
  mark,
  children,
  actions,
  className = "",
}: {
  section: string;
  title: string;
  mark: PageMark;
  children?: ReactNode;
  actions?: ReactNode;
  className?: string;
}) {
  return (
    <header className={`grid gap-6 border-b border-line pb-8 sm:grid-cols-[1fr_auto] sm:items-end ${className}`}>
      <div>
        <p className="flex items-center gap-2 text-sm text-muted">
          <span aria-hidden="true" className="h-px w-6 bg-barn dark:bg-wheat" />
          {section}
        </p>
        <h1 className="mt-3 font-display text-4xl font-semibold sm:text-5xl">{title}</h1>
        {children && <div className="mt-4 max-w-2xl text-muted">{children}</div>}
        {actions && <div className="mt-6 flex flex-wrap gap-3">{actions}</div>}
      </div>
      <div className="hidden sm:block">
        <Mark kind={mark} />
      </div>
    </header>
  );
}
