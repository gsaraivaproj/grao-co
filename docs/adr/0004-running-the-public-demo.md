# ADR-0004: Running the public demo on Fly.io and Neon

- Status: accepted
- Date: 2026-12-07

## Context

ADR-0001 chose Fly.io for the app and Neon for PostgreSQL. Running it in public brings questions that ADR did not settle: how much machine, whether it runs all the time, how Rails talks to Neon's connection pooler, how the demo stays usable after strangers have bought from it, and how strangers are kept from abusing it. Nobody pays for anything here, so it should cost close to nothing, and the first visitor of the day should not wait long.

## Decision

**One `shared-cpu-1x` machine with 512 MB in `iad`, next to Neon's `us-east-1`.** Puma serves the API and the built frontend, and runs Solid Queue in *async* mode: the supervisor, dispatcher, worker and scheduler are threads in Puma's process instead of four forked processes. That is one Ruby process of about 190 MB (measured on Fly after a few purchases), with Thruster at 15 MB and about 230 MB of the machine's 460 MB still free. The job load (a sweep a minute, a few webhooks, the daily reset) is far too small to compete with requests. 256 MB would leave no room for a spike.

**It sleeps when nobody visits: `auto_stop_machines = "stop"`, `min_machines_running = 0`.** Fly stops the machine a few minutes after its last request and boots it on the next one: the first page after a quiet spell took 7.5 s in a measurement on 2026-12-07 (the machine, Rails and Neon's compute all waking), the next ones about 0.3 s. A stopped machine costs only its disk. While it sleeps nothing polls the database, so Neon's compute suspends too. That matters on Neon's free plan: an always-on machine whose Solid Queue polls every second would keep the compute awake around the clock, about 180 compute-hours a month against the free plan's 100.

**Neon is reached through its pooled endpoint at runtime and its direct endpoint for migrations.** The pooled endpoint is PgBouncer in transaction mode: consecutive transactions may run on different server connections, so nothing may depend on session state. Prepared statements are off. Migrations hold a session-level advisory lock for their whole run, which the pooler cannot keep, so Fly's release command (`bin/release`) runs `db:prepare` over the direct endpoint (the same URL without `-pooler`) before each new version starts. The app never migrates at boot. Solid Queue is safe behind the pooler: it takes row locks (`FOR UPDATE SKIP LOCKED`) inside transactions and polls instead of using `LISTEN`.

**Solid Queue has its own database in the same Neon project** (`grao_co_queue` next to `neondb`), as in development. Neon's free plan allows several databases in one project and they share its compute, so it costs nothing, and the app's schema and Solid Queue's stay apart. There is no cache database: nothing uses `Rails.cache`, and the rate limiter keeps its counters in memory.

**The demo resets itself once a day.** `ResetDemoJob` puts every bag back to its catalog stock and removes finished orders (with their reservations and processed Stripe events) older than a day, and carts whose cookie has expired. It never calls Stripe, and it leaves alone anything a buyer may still be in the middle of: an order whose reservation is active is kept, and the restock leaves out the stock active reservations hold. Because the machine sleeps most of the day, a job at a fixed hour would usually be missed; instead it is scheduled every minute and only acts when the last reset (recorded in `demo_resets`) is a day old. (Every ten minutes was tried first and missed visits shorter than that.) The shop only needs a reset while someone uses it, and then it is awake.

**Rate limits per client (Rack::Attack):** 10 checkouts per 10 minutes, 60 cart writes and 60 order lookups a minute, 600 requests per 5 minutes on the rest of `/api`. Stripe's webhooks and the health checks are not limited. The client address comes from `Fly-Client-IP`, which Fly's proxy sets.

**Secrets are Fly secrets** (`DATABASE_URL`, `QUEUE_DATABASE_URL`, `SECRET_KEY_BASE`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`), never in `fly.toml` or the repository. `SECRET_KEY_BASE` replaces Rails' encrypted credentials, which this app does not use. The Stripe publishable key is a build argument, because Vite compiles it into the bundle; it is public by design.

## Alternatives considered

- **`min_machines_running = 1` (always on).** No wake-up at all, but it pays for the machine around the clock and keeps Neon's compute awake past the free plan's hours, for a demo that is idle almost all the time.
- **`auto_stop_machines = "suspend"`.** Fly keeps the machine's memory and resumes it instead of booting, which should take well under a second. Tried and dropped: after a few minutes suspended, the first page took 12.6 s, health checks failed and a checkout in the same minute failed, because the process came back holding database connections that Neon's pooler had long closed.
- **Solid Queue in fork mode.** The recommended default, but five Ruby processes do not fit comfortably in 512 MB, and the isolation buys nothing at this load.
- **Solid Queue's tables in the app's database.** One database fewer, but production would differ from development, and `db:prepare` would have to load both schemas into one database.
- **Migrating through the pooler with `advisory_locks: false`.** Works, but drops the protection against two deploys migrating at once; the direct endpoint costs one line in `bin/release`.
- **A Fly scheduled machine for the reset.** Runs on time even while the app sleeps, but adds a second thing to deploy and pay for, to reset a shop nobody is using.

## Consequences

- The first request after a quiet spell waits for the machine to boot and for Neon's compute to wake (about 7.5 s measured); the README says so.
- Rate-limit counters start from zero after a deploy or restart. With one machine that is the only gap; more machines would need a shared store.
- A visitor's order page works for at least a day; after that the order may be gone, and Stripe's test dashboard still has its PaymentIntent.
- Recurring jobs only run while the machine is awake. The expiry sweep (ADR-0002) catches up on its first run after waking, releasing everything overdue.
