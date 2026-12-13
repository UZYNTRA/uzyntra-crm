import type { ReactNode } from "react";
import { site } from "@/config/site";

export function PageShell({ children }: { children: ReactNode }) {
  return (
    <div className="mx-auto flex min-h-dvh w-full max-w-6xl flex-col px-6 sm:px-12">
      <header className="flex items-center gap-3 border-b border-line py-7">
        <span aria-hidden="true" className="grid size-9 place-items-center rounded-lg bg-signal font-bold text-ink">
          U
        </span>
        <span className="text-sm font-semibold">{site.company}</span>
      </header>
      <main className="flex flex-1 items-center py-16 sm:py-24">{children}</main>
    </div>
  );
}
