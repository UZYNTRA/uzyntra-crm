import { z } from "zod";

const publicConfigSchema = z.object({
  url: z.string().refine((value) => {
    const url = URL.parse(value);
    return url !== null && !url.username && !url.password && !url.search && !url.hash &&
      url.pathname === "/" && (
        url.protocol === "https:" ||
        (url.protocol === "http:" && ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname))
      );
  }),
  publishableKey: z.string().regex(/^sb_publishable_[A-Za-z0-9_-]+$/),
});

export function parsePublicSupabaseConfig(url: unknown, publishableKey: unknown) {
  const result = publicConfigSchema.safeParse({ url, publishableKey });
  if (!result.success) {
    throw new Error("Invalid public Supabase configuration");
  }
  return result.data;
}

export function getPublicSupabaseConfig() {
  return parsePublicSupabaseConfig(
    process.env.NEXT_PUBLIC_SUPABASE_URL,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  );
}
