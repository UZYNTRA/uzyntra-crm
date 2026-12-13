"use client";

import { PageShell } from "@/components/layout/page-shell";

export default function ErrorPage({ reset }: { reset: () => void }) {
  return (
    <PageShell>
      <section>
        <h1 className="text-4xl font-semibold">Something went wrong</h1>
        <button
          type="button"
          onClick={reset}
          className="mt-6 rounded-md bg-signal px-4 py-2 font-semibold text-ink"
        >
          Try again
        </button>
      </section>
    </PageShell>
  );
}
