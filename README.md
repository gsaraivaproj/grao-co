# Grão & Co.

[![CI](https://github.com/gsaraivaproj/grao-co/actions/workflows/ci.yml/badge.svg)](https://github.com/gsaraivaproj/grao-co/actions/workflows/ci.yml)

A small specialty coffee shop: browse single-origin beans, pick a grind and a bag size, and pay with Stripe (test mode).

Rails 8 API + React/TypeScript. Work is tracked as one GitHub issue per pull request.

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
stripe listen --forward-to localhost:3000/api/stripe/webhooks   # prints the whsec_ secret for .env
```

Orders are only marked paid by those webhooks ([ADR-0003](docs/adr/0003-stripe-webhooks-are-the-source-of-truth.md)).

## Tests

```sh
bundle exec rspec            # backend
npm --prefix frontend test   # frontend (Vitest + Testing Library + MSW)
bin/ci                       # every check CI runs: RuboCop, RSpec, ESLint, tsc, Vitest
```

Every pull request runs the same checks in GitHub Actions; a red check blocks the merge.
