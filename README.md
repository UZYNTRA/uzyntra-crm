# UZYNTRA CRM
Private internal CRM and business development platform for UZYNTRA Security.

This repository contains the development bootstrap. The app displays a status page while employee authentication and CRM modules await implementation.

## Stack

The app uses Next.js App Router, strict TypeScript, Tailwind CSS, ESLint, and npm. Supabase PostgreSQL, Auth, and Row Level Security are planned for later phases. GitHub hosts the source. Vercel is the planned deployment platform.

## Local development

Use Node.js 20.9 or newer and npm. At the repository root, run:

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

## Environment and security

The bootstrap runs without environment values. When Supabase is introduced, copy `.env.example` to the ignored `.env.local` and use values for the approved development environment. `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` are browser-visible. Keep `SUPABASE_SERVICE_ROLE_KEY` in server-only code and protected environment configuration.

Keep real credentials, customer records, private documents, database dumps, and confidential security documentation out of this public repository. Future CRM access requires invitation-only authentication, server-side authorization, and PostgreSQL RLS. Use synthetic data for development and testing.

## Project structure

- `src/app` contains the App Router routes, metadata, global Tailwind styles, and fallback views.
- `src/components/layout` contains the shared page shell. `src/components/ui` is reserved for shared UI primitives.
- `src/config` contains public site metadata.
- `src/lib` reserves separate locations for Supabase, authentication, security, and validation.
- `src/types` is reserved for shared application types.
