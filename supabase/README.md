# Supabase

The project-local CLI uses PostgreSQL 17 and starts Supabase services for synthetic development. The config disables public and anonymous signup, enables email verification and TOTP, and exposes the CRM RPC schema. The migrations seed roles and permissions only.

## Windows setup

1. Enable hardware virtualization and use an administrator PowerShell to run `wsl --install` if WSL 2 is missing. Restart if prompted, then run `wsl --update` and `wsl -l -v`. Follow the official instructions for your Windows version. [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install)
2. Install Docker Desktop, select the WSL 2 backend and Linux containers, and wait until the engine is running. Confirm `docker version` lists a Server and `docker compose version` works. [Install Docker Desktop on Windows](https://docs.docker.com/desktop/setup/install/windows-install/)
3. In the repository root, run the following PowerShell commands. Create the network once. If it already exists, inspect it and verify its loopback setting before starting.

```powershell
npm.cmd ci
docker network create --driver bridge --opt com.docker.network.bridge.host_binding_ipv4=127.0.0.1 uzyntra-crm-loopback
docker network inspect --format '{{index .Options "com.docker.network.bridge.host_binding_ipv4"}}' uzyntra-crm-loopback
npx.cmd supabase config validate
npx.cmd supabase start --network-id uzyntra-crm-loopback
docker ps --filter network=uzyntra-crm-loopback --format '{{.Names}} {{.Ports}}'
```

Check that published ports bind to loopback. Stop the stack if Docker reports a wildcard or LAN binding. The API, PostgreSQL, Studio, and Mailpit are on ports 54321–54324, and 54320 is reserved for the shadow database. Use `127.0.0.1` for local app and Supabase URLs. [Local Supabase networking](https://supabase.com/docs/guides/local-development)

Copy `.env.example` to the root `.env.local`. Transfer the local URL, publishable key, and secret key directly into that ignored file from the CLI output. Keep status output out of issue reports and logs. The client configuration expects the current `sb_publishable_` and `sb_secret_` key formats. Keep the project unlinked. Run `npx.cmd supabase stop` when finished.

## Validation

Run `npm.cmd run test:db` against the local stack. The SQL suite exercises database roles and Auth claim context with synthetic rows inside a transaction that rolls back. It checks that the API schema contains no relation or view and that the private tables enforce RLS. For the HTTP signup and two-connection governance checks, verify the named container holds the disposable CRM test database and then run:

```powershell
$env:CRM_DISPOSABLE_LOCAL_DB = '1'
npm.cmd run test:local
Remove-Item Env:CRM_DISPOSABLE_LOCAL_DB
```

A database reset discards local data. Verify the intended disposable stack before using reset. The regular tests require no reset.

## Access boundaries

`crm` contains private tables. Application roles cannot access them directly, even when the caller is a CRM Super Administrator. `crm_api` exposes only explicitly granted RPCs. The non-login function owner has table-specific privileges under RLS. Protected RPCs use the verified Auth identity, current profile and permissions, and `aal2`. Phase 2B must refresh sessions and verify the invitation callback proof before calling the acceptance RPC. The database additionally requires an unexpired pending invitation bound to the verified Auth identity and email. Provider delivery state is independent of invitation acceptance.

Security writes and their audit events commit together. Application roles cannot edit or delete audit entries. Infrastructure database owners still have administrative access, so independent audit retention is a separate deployment control. The operation-request table provides storage for future idempotent operations and currently has no exposed write path.

Use PostgreSQL Read Committed for access-governance RPCs. All sensitive writes take the same transaction lock before reading entitlements or checking the remaining administrators. A committed suspension applies to subsequent protected requests even if an older JWT is presented. Phase 2B will add session revocation and recent MFA checks.

SSR clients for Server Components rely on the upcoming session refresh boundary to persist refreshed cookies. Route Handlers must return the same response passed to the factory so refreshed cookies and no-store headers travel together. Each protected caller must still authorize against the current database profile.
