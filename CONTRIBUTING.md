# Contributing

## One issue, one branch, one pull request

- Every change starts as a GitHub issue that states its scope and when it is done.
- Branch from the work it depends on and name it `<issue number>-short-slug`, e.g. `7-server-cart`.
- One pull request per issue, with `Closes #<issue>` in the body. If a PR starts growing a second concern, split it into another issue.
- Small PRs: a reviewer should be able to read the whole diff in one sitting. Stacked PRs (each based on the previous branch) keep a sequence small without waiting for each merge.

## Commit messages say why

The diff already shows *what* changed. The message explains *why*:

```
Read prices from the variant when adding to the cart

The client used to send the price, so a crafted request could buy a 1 kg
bag for one cent. The server now ignores any price in the payload.
```

- Subject line in the imperative, under ~70 characters.
- Body for anything a reviewer would ask about: the reason, the trade-off, what was ruled out.
- No "fix lint" or "WIP" on their own: fold such fixes into the commit they belong to, or say what the fix protects.

## Before you push

```sh
bin/ci
```

It runs what GitHub Actions runs on every PR: RuboCop, RSpec, ESLint, `tsc` and Vitest. A red check blocks the merge.

If the change touches checkout, payments or webhooks, also run `bin/e2e` (Playwright against Stripe's test mode, see the README). CI cannot run it: it needs Stripe test keys.

## Tests

- Backend: RSpec request specs for every endpoint, model specs for every rule. Build records with FactoryBot factories (`spec/factories`), never by repeating attribute hashes.
- Frontend: Vitest + Testing Library, querying by role and label the way a user would. The API is mocked with MSW, and any request a test did not declare fails it.
- No network in tests. Stripe calls are stubbed and webhook payloads are signed locally with a fake secret.

## Secrets

Nothing secret is committed. Configuration comes from environment variables; `.env.example` and `frontend/.env.example` list every one. Only the Stripe *publishable* key reaches the browser.

## Decisions

Architecture decisions are recorded in [`docs/adr`](docs/adr). Add one when a choice has real alternatives and someone will later ask "why this way?".
