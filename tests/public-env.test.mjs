import assert from "node:assert/strict";
import { test } from "node:test";
import { parsePublicSupabaseConfig } from "../src/lib/supabase/public-env.ts";

const key = "sb_publishable_synthetic_example";

test("allows HTTPS and local loopback HTTP", () => {
  for (const url of ["https://example.invalid", "http://127.0.0.1:54321", "http://[::1]:54321"]) {
    assert.deepEqual(parsePublicSupabaseConfig(url, key), { url, publishableKey: key });
  }
});

test("fails closed on insecure or malformed URLs and absent keys", () => {
  for (const url of [undefined, "bad", "http://example.invalid", "https://user:password@example.invalid",
    "https://example.invalid/api", "https://example.invalid?x=1", "https://example.invalid#x"]) {
    assert.throws(() => parsePublicSupabaseConfig(url, key), /Invalid public Supabase configuration/);
  }
  assert.throws(() => parsePublicSupabaseConfig("https://example.invalid", undefined));
});

test("a secret key is refused and omitted from the error", () => {
  const wrongKey = "sb_secret_synthetic_public_env_test";
  assert.throws(
    () => parsePublicSupabaseConfig("https://example.invalid", wrongKey),
    { message: "Invalid public Supabase configuration" },
  );
});
