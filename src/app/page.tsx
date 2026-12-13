import { PageShell } from "@/components/layout/page-shell";
import { site } from "@/config/site";

export default function Home() {
  return (
    <PageShell>
      <section aria-labelledby="page-title" className="w-full max-w-3xl">
        <h1 id="page-title" className="text-5xl font-semibold tracking-tight sm:text-7xl">
          {site.name}
        </h1>
        <p className="mt-4 text-lg text-muted sm:text-2xl">{site.description}</p>
        <div className="mt-10 flex max-w-xl items-start gap-4 rounded-xl border border-line bg-panel p-5 sm:p-6">
          <span aria-hidden="true" className="mt-2 size-2 shrink-0 rounded-full bg-signal" />
          <div>
            <h2 className="text-base font-semibold">Development Environment</h2>
            <p className="mt-1 text-sm text-muted">Authentication implementation pending</p>
          </div>
        </div>
      </section>
    </PageShell>
  );
}
