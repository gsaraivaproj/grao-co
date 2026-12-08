# Design review: what a first version got wrong

Grão & Co. is a rebuild, from scratch, of a take-home exercise: a small shop with a Stripe checkout. The first version worked, but its review said it was backend heavy, that its organization raised concerns, and that its architecture had gaps, and it asked a set of pointed questions about the checkout. This page takes each point, says what the first version did or left open, and how this one does it, with a pointer to the code or ADR.

## The frontend had less depth than the backend

**Then:** the effort went into the API; the UI was thinner and barely tested.

**Now:** the frontend is treated as half of the product.

- 64 Vitest tests across 11 files, with Testing Library queries by role and label, the way a user finds things, and the API mocked with MSW (any request a test did not declare fails it). Six of the test files also run axe accessibility checks (`frontend/src/test/axe.ts`).
- Real content: twelve coffees with their origin, roast and tasting notes, and SVG artwork drawn for the project. No placeholder text or images.
- Every screen has its loading, empty and error states; there is an error boundary, a not-found page for unknown URLs and unknown orders, and the API's error messages (sold out, rate limited, payments unavailable) reach the buyer.
- No dead UI: the controls that exist (roast filter, pagination, variant picker, cart drawer, checkout) all work and are tested.
- TypeScript strict, ESLint and `tsc` in CI.

## The organization was hard to follow

**Then:** the history did not show how the work was planned or why each change was made.

**Now:** the process is part of the deliverable ([CONTRIBUTING.md](../CONTRIBUTING.md)).

- Every change starts as a GitHub issue with its scope and "done when".
- One issue, one branch, one small pull request, with What / Why / How to verify and `Closes #N`.
- Commit messages say why; fixes go into the commit they belong to, not into a lone "fix lint".
- CI runs every check on every pull request: RSpec, RuboCop, Vitest, ESLint and `tsc`, one job each, so a red mark names what failed.
- Decisions with real alternatives are written down as ADRs ([docs/adr](adr)).

## Who decides that an order is paid

**The question:** who decides that an order is paid? The browser can close mid-payment, lose its connection or be forged.

**Now:** only a Stripe webhook, verified against its signature, marks an order paid, failed, cancelled or refunded ([ADR-0003](adr/0003-stripe-webhooks-are-the-source-of-truth.md)). The endpoint stores the event by Stripe's id and answers 200 at once; a job claims it once and applies it. Redeliveries are no-ops, events arriving out of order are absorbed by a forward-only state machine (`Order#transition_to!`, a conditional `UPDATE`), and an event for an unknown order is recorded and acknowledged instead of retried for days. The browser's "succeeded" only makes the order page wait for the status to change.

## Stock and expiry: a job per order

**Then:** each order scheduled its own job to expire it later. **The questions:** why not one recurring sweep, and how do concurrent stock updates avoid deadlocks?

**Now** ([ADR-0002](adr/0002-stock-reservations-and-the-expiry-sweep.md)):

- Checkout takes stock with one conditional `UPDATE variants SET stock = stock - n WHERE id = ? AND stock >= n`, variants in id order, inside the transaction that saves the order. No lock is held while the buyer pays or while Stripe is called, and two checkouts cannot deadlock. A check constraint keeps stock from going negative.
- The stock is held by a reservation that expires 15 minutes later. A single recurring job runs every minute and releases every overdue reservation, cancelling its PaymentIntent first. If a job is lost, a deploy interrupts it or the app is down, the next run catches up; the `reservations` table is the only place that knows what is held.
- A reservation ends once: release and commit are both conditional updates, so a sweep and a webhook can never both give the stock back.
- `spec/concurrency` proves it with real threads: four buyers for the last bag, exactly one wins.

## A public endpoint could cancel an order

**Then:** a public endpoint could cancel an order, with nothing tying it to the buyer.

**Now:** no endpoint cancels or edits an order (`config/routes.rb`). An order is created by checkout and changes state only through Stripe's signed webhooks and the expiry sweep.

## Orders reachable by their PaymentIntent id

**Then:** an order was reachable by its Stripe PaymentIntent id, an identifier that travels through the browser, logs and Stripe's dashboard and was never meant to be a key.

**Now:** each order has a random public token (32 base58 characters, about 187 bits), and `GET /api/orders/:token` is the only way to read an order from outside: not by id, not by PaymentIntent id. The response is marked `Cache-Control: private, no-store`, and the token is filtered out of the request log.

## Calling Stripe on every read

**Then:** showing an order asked Stripe for the payment's state on each read.

**Now:** the webhook stores what the page needs (status, card brand, last four digits, decline message) on the order, so reads never call Stripe. The app calls Stripe in two places only: creating the PaymentIntent at checkout, and cancelling it when the sweep expires an order.

## Card data and personal data

**The question:** what does the app store and log about the buyer and the card?

**Now:**

- The card number never reaches the app: the Payment Element sends it from the browser to Stripe. The database keeps only the brand and last four digits (a check constraint allows exactly four digits).
- From each Stripe event, only the facts the shop acts on are kept; the raw payload (billing name, address, email, card fingerprint) is dropped on arrival.
- The webhook body is read only as raw bytes to verify the signature and is never parsed into request params, so it cannot appear in the request log; jobs are enqueued with a record id, not the payload (`spec/requests/stripe_webhook_logging_spec.rb`).
- The checkout's shipping details and the cart and order tokens are filtered from the logs. A scan of the production logs found none of them.

## Product variants

**The question:** how are product variants modelled, with their own price and stock?

**Now:** each product has variants, one per grind (whole bean, filter, espresso) and bag size (250 g, 1 kg). Each variant is a SKU with its own price and stock, unique per product, grind and weight, with database constraints (positive price and weight, allowed grinds, stock never negative). The cart and the reservation hold variants; an order line keeps a copy of the SKU, name, grind, weight and price at checkout, so later catalog changes do not rewrite past orders.

## Also answered

- **The cart survives a refresh:** it lives on the server, found from a signed cookie, so a visitor only ever reaches their own cart. Prices always come from the server.
- **Tests build records with FactoryBot factories** (`spec/factories`), not repeated attribute hashes, and never touch the network: Stripe calls are stubbed and webhooks are signed locally with a fake secret.
- **The claims are measured:** concurrency specs, a k6 load test and Playwright E2E against Stripe's real test mode, also run against the live demo (see the [README](../README.md#the-numbers)).
