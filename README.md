# Grão & Co.

[![CI](https://github.com/gsaraivaproj/grao-co/actions/workflows/ci.yml/badge.svg)](https://github.com/gsaraivaproj/grao-co/actions/workflows/ci.yml)

A small specialty coffee shop with Stripe checkout: twelve single-origin coffees, each sold by grind and bag size, paid with Stripe's Payment Element. Rails 8 API + React/TypeScript, on Fly.io and Neon.

**Live demo: https://grao-co.fly.dev**. Stripe test mode: pay with **4242 4242 4242 4242**, any future expiry date and any security code; nothing is charged. The machine sleeps when nobody visits, so the first page after a quiet spell takes several seconds (7.5 s measured). The demo resets itself once a day.

**What this shows**

- **Stripe done the safe way:** only a signed webhook marks an order paid; events are stored, processed once, and absorbed in any order. No card data is stored, and payloads stay out of the logs.
- **No overselling:** stock is reserved with one conditional `UPDATE` and released by a recurring sweep if nobody pays, proven by a concurrency spec with real threads.
- **A frontend as tested as the backend:** 64 Vitest tests (Testing Library, MSW, axe checks), loading, empty and error states, an error boundary and a not-found page. 247 RSpec examples on the backend.
- **Measured, not claimed:** a k6 load test, Playwright E2E against Stripe's real test mode, and the same E2E suite passing against the public URL.
- **Organization:** one issue, one branch, one small PR each; commits that say why; CI runs every check on every PR; four ADRs. What a first version of this checkout got wrong is in [docs/design-review.md](docs/design-review.md).

## How a payment works

```mermaid
sequenceDiagram
    autonumber
    participant B as Browser
    participant A as Rails API
    participant DB as PostgreSQL
    participant S as Stripe
    participant J as Solid Queue jobs

    B->>A: POST /api/checkout (cart cookie, shipping)
    A->>DB: one transaction: order priced on the server,<br/>stock taken (UPDATE ... WHERE stock >= n),<br/>reservation expiring in 15 min
    A->>S: create PaymentIntent (no locks held)
    S-->>A: client_secret
    A-->>B: order (with its public token) + client_secret
    B->>S: card confirmed in the Payment Element (never touches the app)
    B->>A: GET /api/orders/:token (polls while waiting)
    S->>A: POST /api/stripe/webhooks (signed)
    A->>DB: store event by Stripe id, enqueue job, answer 200
    J->>DB: claim event once: order paid, stock committed, cart emptied
    B->>A: GET /api/orders/:token
    A-->>B: paid, Visa ending in 4242 (from the database, no Stripe call)
    Note over J,S: Every minute, reservations past expires_at:<br/>cancel the PaymentIntent, mark the order expired, give the stock back.
```

A declined card leaves the order `failed` with its stock still held, so the buyer can try another card on the same PaymentIntent until the reservation expires. A webhook for an order the app does not know is acknowledged and recorded, not retried.

## The numbers

### Nobody gets the last bag twice

`spec/concurrency` (part of the normal suite and of CI) runs real threads, each on its own PostgreSQL connection, outside the per-test transaction:

- Four buyers send `POST /api/checkout` for the last bag at the same moment, through the whole Rack stack. Exactly one gets `201`, the others `409 insufficient_stock`; stock ends at 0, never below; the losers leave no order, reservation or PaymentIntent behind. Removing the `stock >= n` condition makes it fail.
- The same race on `Reservation.take!` alone, a double release by two sweeps, and two checkouts taking shared variants in opposite orders without deadlocking.
- A payment and an expiry racing for the same order: exactly one wins.

### Load test (k6)

`script/load/run` starts the API in production mode on its own databases; each k6 iteration is a new visitor (catalog, product, add a bag, check out). Checkout does all its real work in PostgreSQL; only the PaymentIntent call goes to a local stand-in (`script/load/fake_stripe.ru`), because Stripe's test mode would measure Stripe's rate limiter instead of this app. `FAKE_STRIPE_LATENCY_MS` adds Stripe's wait back.

20 virtual users, no think time, 80 s per run, 2026-12-06:

| Run | p95 catalog | p95 product | p95 cart add | p95 checkout | Throughput | Errors |
| --- | --- | --- | --- | --- | --- | --- |
| Stripe answers at once, 3 Puma threads | 31 ms | 30 ms | 33 ms | 36 ms | 742 req/s, 186 checkouts/s | 0 of 59,384 |
| Stripe takes 300 ms, 3 Puma threads | 1.32 s | 663 ms | 1.00 s | 1.64 s | 35 req/s, 8.8 checkouts/s | 0 of 2,828 |
| Stripe takes 300 ms, 10 Puma threads | 258 ms | 358 ms | 370 ms | 617 ms | 103 req/s, 25.7 checkouts/s | 0 of 8,232 |

After the first run, every one of the 14,846 orders had exactly one active reservation, and every variant's stock plus its reserved quantity still added up to the starting stock.

- **It is a laptop, not a server.** k6, Puma and PostgreSQL shared one Apple M5 Pro laptop over loopback, with no TLS, proxy or network between them. The absolute numbers will differ on Fly.io; the shape carries over.
- **The app's own work is cheap.** With Stripe out of the way, a checkout costs about the same as reading the catalog.
- **The Stripe call sets the limit.** Each checkout holds a Puma thread while it waits, so one process tops out near threads ÷ latency (3 ÷ 0.3 s = 10 checkouts/s). More threads or processes is the lever, within the database's connection limit.
- **300 ms is an assumption** about Stripe's latency, not a measurement. Not covered: Stripe's own limits, webhooks under load, the sweep, the frontend.

### End to end, against Stripe's real test mode (Playwright)

`bin/e2e` builds fresh databases, starts the API, Vite and `stripe listen`, and types into Stripe's real Payment Element in Chromium:

| Card | What is checked |
| --- | --- |
| 4242 4242 4242 4242 | Browse → cart → checkout → pay; the order page says paid only after the webhook was processed, shows "Visa ending in 4242", and the cart is empty |
| 4000 0000 0000 0002, then 4242 | The decline keeps the buyer on the payment step with Stripe's message; the second card pays the same order |
| 4000 0025 0000 3155 | The 3-D Secure challenge is completed, then the order is paid |

Plus the test-mode banner and two not-found pages. These tests need Stripe keys and Stripe's servers, so they are not a CI check; they are run before any change to checkout, payments or webhooks.

### In production (2026-12-07)

| Check | Result |
| --- | --- |
| `E2E_BASE_URL=https://grao-co.fly.dev npx playwright test` | 6/6 passed, paid through the registered webhook endpoint (no `stripe listen`) |
| Data after the runs | 18 Stripe events `applied`, 8 orders `paid`, 0 failed jobs |
| Memory | Puma (with Solid Queue as threads) 191 MB, Thruster 15 MB; about 230 MB of 460 MB free |
| Idle machine **suspended**, 400 s | First page 12.6 s, failed health checks, a failed purchase: the process resumed holding connections Neon's pooler had closed. Dropped |
| Idle machine **stopped**, 400 s | First page 7.5 s, then about 0.3 s; the purchase passed. Kept |
| Log scan | No name, address, email, `billing_details`, card fingerprint, `whsec_`, `sk_test_` or database URL; order paths only as `/orders/[FILTERED]` |

## Decisions (ADRs)

| ADR | Decision |
| --- | --- |
| [0001](docs/adr/0001-stack-and-hosting.md) | Rails 8 API + React/TypeScript, Solid Queue inside Puma (no Redis), Fly.io + Neon |
| [0002](docs/adr/0002-stock-reservations-and-the-expiry-sweep.md) | Stock taken with a conditional `UPDATE`; reservations released by a recurring sweep, not a job per order |
| [0003](docs/adr/0003-stripe-webhooks-are-the-source-of-truth.md) | Only signed webhooks change payment status; stored, processed once, order-independent; payloads never kept or logged |
| [0004](docs/adr/0004-running-the-public-demo.md) | One small machine that stops when idle, Neon's pooler, a daily demo reset, rate limits |

## How it was built

Every change started as a GitHub issue with its scope and "done when", and became one branch and one small pull request (stacked on the previous one) with `Closes #N`. Commits say why, not what ([CONTRIBUTING.md](CONTRIBUTING.md)). GitHub Actions runs RSpec, RuboCop, Vitest, ESLint and `tsc` on every PR, one job per check.

The specs stub Stripe, so they could not see what only real Stripe or real load shows. Running the E2E suite against Stripe's test mode, and the load test, found five bugs, each fixed in its own commit with a test:

1. Every real checkout failed: the pinned Stripe API version refuses `payment_method_types`.
2. A buyer who paid with a second card after a decline was told the payment failed, and the page stopped checking.
3. The PaymentIntent idempotency key used the order id, which repeats across databases on one Stripe account.
4. `bin/setup` left a new development queue database without Solid Queue's tables, so webhooks were never processed.
5. A new Stripe client per call made concurrent checkouts wait for each other (3.2 checkouts/s); one shared client fixed it.

## Run it locally

Ruby 3.4.9 and Node 26 (pinned in `.tool-versions`), and PostgreSQL 16 (a local server, or `docker compose up -d` with the `DB_*` values in `.env` described in `.env.example`).

```sh
bin/setup   # gems, npm packages, .env files, the database with the catalog
bin/dev     # Rails API on :3000 (with the jobs) and Vite on :5173
```

Open http://localhost:5173; Vite forwards `/api` to Rails, so the browser talks to one origin. If port 3000 is taken, run `API_PORT=3001 bin/dev`.

Configuration comes only from environment variables; nothing secret is committed. `.env.example` lists the database and the Stripe secret and webhook keys for Rails; `frontend/.env.example` the API base URL and the Stripe publishable key (public by design).

### Tests

```sh
bin/ci             # what CI runs: RuboCop, RSpec, ESLint, tsc, Vitest
bin/e2e            # Playwright against Stripe's test mode (--headed to watch)
script/load/run    # k6 load test; FAKE_STRIPE_LATENCY_MS=300 adds Stripe's wait
```

`bin/e2e` needs the [Stripe CLI](https://docs.stripe.com/stripe-cli) and Stripe **test** keys in a file outside the repo, `~/.config/grao-co/stripe.env` by default (or point `GRAO_STRIPE_ENV` at another), with `STRIPE_SECRET_KEY=sk_test_...` and `VITE_STRIPE_PUBLISHABLE_KEY=pk_test_...`. It refuses live keys. The load test needs [k6](https://k6.io).

### Payments (Stripe test mode)

Without Stripe keys the catalog and the cart work, and checkout says payments are not configured. To take test payments, set `STRIPE_SECRET_KEY` and `STRIPE_WEBHOOK_SECRET` in `.env` and `VITE_STRIPE_PUBLISHABLE_KEY` in `frontend/.env`, and forward Stripe's webhooks with the [Stripe CLI](https://docs.stripe.com/stripe-cli):

```sh
stripe listen --forward-to localhost:3000/api/stripe/webhooks \
  --events payment_intent.succeeded,payment_intent.payment_failed,payment_intent.canceled,charge.succeeded,charge.refunded
# prints the whsec_ secret for .env
```

Which payment methods the Payment Element offers is set in the Stripe Dashboard (the API refuses a per-request list).

## Deployment (Fly.io + Neon)

One Fly.io machine, PostgreSQL on Neon ([ADR-0004](docs/adr/0004-running-the-public-demo.md)).

- The `Dockerfile` builds the frontend in a Node stage; Rails serves the hashed assets from `public/` and `index.html` for every page URL.
- `fly.toml` holds everything that is not secret. Secrets are set with `fly secrets`: `DATABASE_URL` and `QUEUE_DATABASE_URL` (Neon's pooled URLs for the app's database and Solid Queue's), `SECRET_KEY_BASE`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`.
- `bin/release` runs before each new version starts: `db:prepare` over Neon's direct endpoint (migrations need a session lock the pooler cannot hold), seeding a new database.
- Stripe's webhook endpoint is `https://grao-co.fly.dev/api/stripe/webhooks`, subscribed to the five events above.

```sh
fly deploy --ha=false --build-arg VITE_STRIPE_PUBLISHABLE_KEY=pk_test_...   # compiled into the bundle
```

`--ha=false` keeps it to one machine: a second would double the cost and split the in-memory rate limits. A deploy goes live only after `GET /api/health` (Rails and a database round trip) passes.

## License

[MIT](LICENSE)
