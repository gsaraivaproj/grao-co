# Grão & Co.

[![CI](https://github.com/gsaraivaproj/grao-co/actions/workflows/ci.yml/badge.svg)](https://github.com/gsaraivaproj/grao-co/actions/workflows/ci.yml)

A small specialty coffee shop: browse single-origin beans, pick a grind and a bag size, and pay with Stripe (test mode).

Rails 8 API + React/TypeScript. Work is tracked as one GitHub issue per pull request.

**Live demo: https://grao-co.fly.dev** (Stripe test mode: pay with 4242 4242 4242 4242, any future expiry date and any security code; nothing is charged). The machine sleeps when nobody visits, so the first page after a quiet spell takes several seconds (about 7.5 s measured). The demo resets itself once a day.

## Run it locally

Requirements: Ruby 3.4.9 and Node 26 (versions pinned in `.tool-versions`), and PostgreSQL 16 — either a local server or the one in `docker-compose.yml`.

```sh
bin/setup   # installs gems and npm packages, creates .env files, prepares the database
bin/dev     # Rails API on :3000 (with the Solid Queue jobs) and Vite on :5173
```

Open http://localhost:5173. Vite forwards `/api` to Rails, so the browser only talks to one origin.

No local PostgreSQL? Run `docker compose up -d` and fill in the `DB_*` values in `.env` as described in `.env.example`. If port 3000 is taken, run `API_PORT=3001 bin/dev`.

## Configuration

Everything environment-specific comes from environment variables; nothing secret is committed.

| File | What it holds |
| --- | --- |
| `.env.example` | Database connection and the Stripe secret and webhook keys for Rails |
| `frontend/.env.example` | `VITE_API_BASE_URL` and the Stripe **publishable** key (public by design) |

## Payments (Stripe test mode)

The shop runs without Stripe keys: the catalog and the cart work, and checkout says payments are not configured. To take test payments, put test-mode keys in `.env` (`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`) and `frontend/.env` (`VITE_STRIPE_PUBLISHABLE_KEY`), and forward Stripe's webhooks to the API with the [Stripe CLI](https://docs.stripe.com/stripe-cli):

```sh
stripe listen --forward-to localhost:3000/api/stripe/webhooks \
  --events payment_intent.succeeded,payment_intent.payment_failed,payment_intent.canceled,charge.succeeded,charge.refunded
# prints the whsec_ secret for .env
```

Which payment methods the Payment Element offers is set in the Stripe Dashboard (the API refuses a per-request list).

Orders are only marked paid by those webhooks ([ADR-0003](docs/adr/0003-stripe-webhooks-are-the-source-of-truth.md)).

## Deployment (Fly.io + Neon)

The public demo runs on one Fly.io machine, with PostgreSQL on Neon; [ADR-0004](docs/adr/0004-running-the-public-demo.md) explains the choices (machine size, sleeping, the pooler, the daily reset, the rate limits).

- `Dockerfile` builds the frontend in a Node stage and Rails serves it: the hashed assets from `public/`, and `index.html` for every page URL.
- `fly.toml` holds everything that is not secret. The secrets are set with `fly secrets`: `DATABASE_URL` and `QUEUE_DATABASE_URL` (Neon's **pooled** URLs for the app's database and Solid Queue's), `SECRET_KEY_BASE`, `STRIPE_SECRET_KEY` and `STRIPE_WEBHOOK_SECRET`.
- `bin/release` runs on every deploy, before the new version starts: `db:prepare` over Neon's direct endpoint (migrations need a session lock the pooler cannot hold), seeding the catalog into a new database.
- Stripe's webhook endpoint is `https://grao-co.fly.dev/api/stripe/webhooks`, subscribed to the five events the app handles.

```sh
fly deploy --ha=false --build-arg VITE_STRIPE_PUBLISHABLE_KEY=pk_test_...   # the publishable key is compiled into the bundle
```

`--ha=false` keeps it to one machine: Fly's first deploy otherwise starts a second one, which would double the cost and split the in-memory rate limits. The health check is `GET /api/health` (Rails and a database round trip); a deploy only goes live once it passes.

## Tests

```sh
bundle exec rspec            # backend
npm --prefix frontend test   # frontend (Vitest + Testing Library + MSW)
bin/ci                       # every check CI runs: RuboCop, RSpec, ESLint, tsc, Vitest
```

Every pull request runs the same checks in GitHub Actions; a red check blocks the merge.

## Proofs

The claims above, measured. Each one can be re-run with the command next to it.

### Nobody gets the last bag twice

`bundle exec rspec spec/concurrency` (part of the normal suite and of CI). These specs run real threads, each on its own PostgreSQL connection, outside the per-test transaction, so the database decides the races exactly as in production:

- `checkout_spec.rb`: four buyers, each with the last bag in their own cart, send `POST /api/checkout` at the same moment through the whole Rack stack (cookie, controller, `Checkout`, the stubbed Stripe call). Exactly one gets `201`; the others get `409 insufficient_stock`; the stock ends at 0, never below; the losers leave no order, reservation or PaymentIntent behind. Removing the `stock >= n` condition from the stock update makes it fail.
- `stock_reservation_spec.rb`: the same race on `Reservation.take!` alone, a double release by two sweeps, and two checkouts taking shared variants in opposite orders without deadlocking.
- `order_transitions_spec.rb`: a payment and an expiry racing for the same order; exactly one wins.

### Load test (k6)

```sh
script/load/run                             # 20 virtual users, 60 s at full load
FAKE_STRIPE_LATENCY_MS=300 script/load/run  # each PaymentIntent call takes 300 ms
```

It needs [k6](https://k6.io). The script starts the API in **production mode** (eager loading, quiet logs, Puma's default single process) on its own `grao_co_load` databases, built from the seeds with stock raised so the run never sells out. Each k6 iteration is a new visitor: list the catalog, open a coffee, add a bag, check out. Checkout does all its real work (order, reservation, conditional stock update in PostgreSQL); only the PaymentIntent call goes to `script/load/fake_stripe.ru`, a local stand-in. Stripe's test mode is the wrong target: thousands of PaymentIntents would flood the test dashboard and hit its rate limit, so the run would measure Stripe's limiter instead of this app. The stand-in can add Stripe's wait back (`FAKE_STRIPE_LATENCY_MS`), because leaving it out would flatter checkout.

Results on 2026-12-06, 20 virtual users with no think time, 80 s per run, on an Apple M5 Pro laptop (15 cores, 24 GB RAM) running k6, Rails and PostgreSQL 16 together:

| Run | p95 catalog | p95 product | p95 cart add | p95 checkout | Throughput | Errors |
| --- | --- | --- | --- | --- | --- | --- |
| Stripe answers at once, 3 Puma threads | 31 ms | 30 ms | 33 ms | 36 ms | 742 req/s, 186 checkouts/s | 0 of 59,384 |
| Stripe takes 300 ms, 3 Puma threads | 1.32 s | 663 ms | 1.00 s | 1.64 s | 35 req/s, 8.8 checkouts/s | 0 of 2,828 |
| Stripe takes 300 ms, 10 Puma threads (`RAILS_MAX_THREADS=10`) | 258 ms | 358 ms | 370 ms | 617 ms | 103 req/s, 25.7 checkouts/s | 0 of 8,232 |

After the first run, every one of the 14,846 orders had exactly one active reservation, and every variant's stock plus its reserved quantity still added up to the starting stock.

What these numbers mean, and what they don't:

- **It is a laptop, not a server.** k6, Puma and PostgreSQL shared the same machine, over loopback, with no TLS, no proxy and no network between them. Absolute numbers will be different on Fly.io; what carries over is the shape.
- **The app's own work is cheap.** With Stripe out of the way, a checkout (reserve stock, write the order, update stock with a conditional `UPDATE`) costs about the same as reading the catalog.
- **The Stripe call sets the limit.** Each checkout holds a Puma thread while it waits for Stripe, so one process tops out near threads ÷ Stripe latency (3 ÷ 0.3 s = 10 checkouts/s), and every other request queues behind them. More threads (or processes) is the lever, within the database's connection limit. The load test found that the app was not even reaching that limit at first: building a new Stripe client per call made concurrent calls run one after another (3.2 checkouts/s); one shared client fixed it.
- **300 ms is an assumption** for Stripe's PaymentIntent creation, not a measurement.
- **Not covered:** Stripe's own limits, webhook processing under load, the expiry sweep, the frontend.

### End to end, with Stripe's real test mode (Playwright)

```sh
bin/e2e            # or bin/e2e --headed to watch
```

It needs the [Stripe CLI](https://docs.stripe.com/stripe-cli) and Stripe **test** keys in a file outside the repo, `~/.config/grao-co/stripe.env` by default (or point `GRAO_STRIPE_ENV` at another):

```sh
STRIPE_SECRET_KEY=sk_test_...
VITE_STRIPE_PUBLISHABLE_KEY=pk_test_...
```

`bin/e2e` refuses live keys. It rebuilds `grao_co_e2e` databases from the seeds, starts the API (with its Solid Queue jobs) on :3055, Vite on :5174 and `stripe listen` forwarding the webhooks to the API (no `stripe login` needed: it uses the secret key), then runs three purchases (and a few page checks) in Chromium, typing into Stripe's real Payment Element:

| Card | What is checked |
| --- | --- |
| 4242 4242 4242 4242 | Browse → add to cart → checkout → pay; the order page says paid only after Stripe's webhook was processed, shows "Visa ending in 4242", and the cart is empty |
| 4000 0000 0000 0002, then 4242 | The decline keeps the buyer on the payment step with Stripe's message; the `payment_failed` webhook marks the order failed; the second card pays the same order |
| 4000 0025 0000 3155 | Stripe's 3-D Secure test challenge is completed, then the order is paid |

The same tests check a deployed copy, against its own webhook endpoint (the order is only paid if the deployed app received Stripe's webhook):

```sh
cd frontend && E2E_BASE_URL=https://grao-co.fly.dev npx playwright test
```

`e2e/pages.spec.ts` also checks the test-mode banner and the not-found pages.

These tests are **not part of CI** and not a required check: CI has no Stripe keys, and they depend on Stripe's servers. Run them before changing anything in checkout, payments or webhooks.

The first runs, and debugging them, found four real bugs, each fixed with its own test: every checkout failed against Stripe's current API (`payment_method_types` is refused); a buyer who paid with a second card after a decline was told "The payment didn't go through" and the page stopped checking; the PaymentIntent idempotency key used the order id, which repeats across databases on the same Stripe account; and `bin/setup` left a new development queue database without Solid Queue's tables, so webhooks could not be processed.

