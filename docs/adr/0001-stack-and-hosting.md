# ADR-0001: Stack and hosting

- Status: accepted
- Date: 2026-12-05

## Context

Grão & Co. is a small online coffee shop: a catalog with product variants, a cart, Stripe checkout and order handling. One person builds and runs it. The frontend has to be as solid as the backend: tested, accessible, with real loading, empty and error states. It should cost close to nothing to host and be simple to operate.

## Decision

**Backend: Rails 8 in API mode on PostgreSQL.**
API mode keeps Rails to JSON endpoints, so the frontend owns every screen and there is a single rendering model to test. PostgreSQL gives us foreign keys, check constraints and conditional updates, which carry the integrity rules (price above zero, stock never negative) instead of trusting application code alone.

**Frontend: React + TypeScript (strict) with Vite and Tailwind**, tested with Vitest, Testing Library and MSW.
Strict TypeScript and typed API responses catch contract drift at build time; MSW lets tests exercise the real fetch code against declared responses.

**Background jobs: Solid Queue, running inside the Puma process. No Redis.**
The workload is small and periodic (expiring unpaid orders, retrying webhooks). Solid Queue stores jobs in PostgreSQL, so there is one datastore to run and back up, and jobs commit in the same database as the data they change. Running it as a Puma plugin means one process to deploy. If job volume ever competes with web requests, the same code moves to a separate `bin/jobs` process with no changes.

**Hosting: Fly.io for the app, Neon for PostgreSQL.**
One Fly machine runs Puma (web + jobs) and Rails serves the built frontend from `public/`, so the browser and the API share one origin: no CORS, and cookies work without cross-site settings. Neon provides managed PostgreSQL with a free tier and branching. Both are configured with environment variables, so nothing about them is in the code.

## Alternatives considered

- **Full-stack Rails with Hotwire.** Less code overall, but this project deliberately puts the same weight on a typed, tested frontend as on the backend.
- **Next.js or another Node backend.** Would unify the language, but Rails gives migrations, a mature ORM with database constraints and a job system out of the box.
- **Sidekiq + Redis.** The standard choice at scale; here it would add a second datastore and a second process for a handful of jobs.
- **Heroku / Render.** Comparable; Fly's per-machine pricing and Neon's free tier keep a portfolio app close to free.
- **Serving the frontend from a separate static host.** Cheap, but it brings CORS and cross-site cookie rules into the cart, for no gain at this size.

## Consequences

- Two toolchains (Ruby and Node) in development and CI; `bin/setup`, `bin/dev` and `bin/ci` hide that behind one command each.
- Job throughput is bounded by the web machine until jobs move to their own process.
- The production build has to compile the frontend into `public/` before Rails boots.
