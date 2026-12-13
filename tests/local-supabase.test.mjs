import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { randomUUID } from "node:crypto";
import { loadEnvFile } from "node:process";
import { test } from "node:test";
import { promisify } from "node:util";

const run = promisify(execFile);
const databaseContainer = "supabase_db_uzyntra-crm";

async function query(sql) {
  return run("docker", ["exec", databaseContainer, "psql", "-XAt", "-v", "ON_ERROR_STOP=1",
    "-U", "postgres", "-d", "postgres", "-c", sql], { timeout: 20_000 });
}

test("local Auth rejects signup through the API", async () => {
  loadEnvFile(".env.local");
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  assert.match(key ?? "", /^sb_publishable_[A-Za-z0-9_-]+$/);
  const response = await fetch("http://127.0.0.1:54321/auth/v1/signup", {
    method: "POST",
    headers: {
      apikey: key,
      "Content-Type": "application/json",
      "X-Supabase-Api-Version": "2024-01-01",
    },
    body: JSON.stringify({ email: `${randomUUID()}@example.com`, password: randomUUID() }),
    signal: AbortSignal.timeout(10_000),
  });
  assert.equal(response.ok, false);
  assert.equal((await response.json()).code, "signup_disabled");
});

test("overlapping administrator suspensions preserve one active administrator", async () => {
  assert.equal(process.env.CRM_DISPOSABLE_LOCAL_DB, "1",
    "Confirm the named Docker container runs your disposable CRM test database.");
  const { stdout } = await run("docker", ["inspect", "--format", "{{.Name}}", databaseContainer]);
  assert.equal(stdout.trim(), `/${databaseContainer}`);

  const first = randomUUID();
  const second = randomUUID();
  const fixtureIds = `('${first}', '${second}')`;
  const suspend = (actor, target) => query(`
    begin;
    set local lock_timeout = '5s';
    set local role authenticated;
    select set_config('request.jwt.claims', '{"sub":"${actor}","role":"authenticated","aal":"aal2"}', true);
    select crm_api.set_account_suspended('${target}', true);
    select pg_sleep(1);
    commit;
  `);

  await query(`
    begin;
    insert into auth.users (id, email, email_confirmed_at) values
      ('${first}', '${first}@example.invalid', now()), ('${second}', '${second}@example.invalid', now());
    insert into crm.profiles (id, role_id, display_name)
      select fixture.id, r.id, 'Concurrency fixture'
      from (values ('${first}'::uuid), ('${second}'::uuid)) fixture(id)
      cross join crm.roles r where r.code = 'super_admin';
    commit;
  `);
  try {
    const results = await Promise.allSettled([suspend(first, second), suspend(second, first)]);
    assert.equal(results.filter((result) => result.status === "fulfilled").length, 1);
    const denial = results.find((result) => result.status === "rejected");
    assert.match(denial?.reason.stderr ?? "", /CRM access denied/);
    const { stdout: survivors } = await query(`
      select count(*) from crm.profiles where id in ${fixtureIds} and status = 'active'
    `);
    assert.equal(survivors.trim(), "1");
  } finally {
    await query(`
      begin;
      delete from crm.audit_logs where actor_id in ${fixtureIds};
      delete from crm.profiles where id in ${fixtureIds};
      delete from auth.users where id in ${fixtureIds};
      commit;
    `);
  }
});
