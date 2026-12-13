# UZYNTRA CRM
Private internal CRM and business development platform for UZYNTRA Security.

The app displays a development status page. Phase 2A adds the local Supabase and database security foundation. Employee sign-in and administrative screens are planned for Phase 2B.

## Stack

The app uses Next.js App Router, strict TypeScript, Tailwind CSS, ESLint, and npm. Local development uses Supabase PostgreSQL, Auth, and Row Level Security. GitHub hosts the source. Vercel is the planned deployment platform.

## Local development

Use Node.js 22.18 or newer and npm. At the repository root, run:

```sh
npm ci
npm run dev
```

Open http://localhost:3000. In Windows PowerShell, use `npm.cmd` if local execution policy blocks `npm.ps1`.

| Command | Purpose |
| --- | --- |
| `npm run dev` | Start the Next.js development server |
| `npm run lint` | Run ESLint |
| `npm run typecheck` | Generate route types and check TypeScript |
| `npm run build` | Create the production build |
| `npm start` | Serve the production build locally |
| `npm test` | Check environment validation |
| `npm run test:bundle` | Scan the built browser artifacts for privileged configuration |
| `npm run test:db` | Run the local database security suite |
| `npm run test:local` | Test signup denial and concurrent governance against the disposable local stack |

## Environment and security

The status page runs without environment values. For local Supabase operations, copy `.env.example` to the ignored `.env.local`. Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` to the local API URL and publishable key. Store the local secret only under `SUPABASE_SECRET_KEY`. Privileged Auth uses a server-only module and a separate client. See the [local Supabase instructions](supabase/README.md).

Keep real credentials, customer records, private documents, database dumps, and confidential security documentation out of this public repository. Future CRM access requires invitation-only authentication, server-side authorization, and PostgreSQL RLS. Use synthetic data for development and testing.

## Project structure

- `src/app` contains the App Router routes, metadata, global Tailwind styles, and fallback views.
- `src/components/layout` contains the shared page shell. `src/components/ui` is reserved for shared UI primitives.
- `src/config` contains public site metadata.
- `src/lib` contains browser and server Supabase factories and verified identity handling.
- `src/types` is reserved for shared application types.
- `supabase` contains local configuration, ordered migrations, and SQL authorization tests.
