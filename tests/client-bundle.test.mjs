import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import { test } from "node:test";

test("built browser artifacts exclude privileged configuration", async () => {
  const root = ".next/static";
  const entries = await readdir(root, { recursive: true, withFileTypes: true });
  const artifacts = entries.filter((entry) => entry.isFile() && /\.(?:js|map)$/.test(entry.name));
  assert.ok(artifacts.length, "Run the production build before this test.");

  for (const file of artifacts) {
    const code = await readFile(join(file.parentPath, file.name), "utf8");
    assert.doesNotMatch(code, /SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY/);
    const sentinel = process.env.CRM_BUNDLE_TEST_SENTINEL;
    if (sentinel) assert.ok(!code.includes(sentinel), "Build sentinel is in a browser artifact");
  }
});
