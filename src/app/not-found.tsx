import Link from "next/link";
import { PageShell } from "@/components/layout/page-shell";

export default function NotFound() {
  return (
    <PageShell>
      <section>
        <h1 className="text-4xl font-semibold">Page not found</h1>
        <Link href="/" className="mt-6 inline-block text-signal underline underline-offset-4">
          Return to the home page
        </Link>
      </section>
    </PageShell>
  );
}
