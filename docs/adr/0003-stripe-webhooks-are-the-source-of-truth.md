# ADR-0003: Stripe webhooks are the source of truth for payment

- Status: accepted
- Date: 2026-12-06

## Context

The browser confirms the payment with Stripe directly (the card never touches this app), so the shop learns the result in one of two ways: the browser tells it, or Stripe does. The browser can close mid-payment, lose its connection, or be lying. Stripe's webhooks arrive even when nobody is watching, but they come with their own rules: they can be delivered more than once, in any order, and are retried for days until they get a 2xx answer.

The order page also needs to show how an order was paid ("Visa ending 4242") without calling Stripe each time someone opens it.

## Decision

**Only a webhook marks an order paid, failed, cancelled or refunded.** The browser's "payment succeeded" only makes the confirmation page start waiting for the order's status to change (#13).

**Receiving is separate from processing.**

1. `POST /api/stripe/webhooks` verifies the `Stripe-Signature` header against `STRIPE_WEBHOOK_SECRET` (HMAC-SHA256 of the timestamp and the raw body, with Stripe's 5-minute tolerance against replays). A bad or missing signature gets 400 and nothing is stored.
2. The event is stored in `stripe_events`, keyed by Stripe's event id (unique index, `create_or_find_by!`), and `ProcessStripeEventJob` is enqueued. The endpoint answers 200 in milliseconds, well inside Stripe's timeout, whatever processing will involve.
3. The job claims the event (`UPDATE ... SET processed_at = now WHERE id = ? AND processed_at IS NULL`), applies it and records the outcome in one transaction. If anything raises, all of it rolls back and the job retries.

**A redelivery is a no-op.** Delivering an event that was already processed finds its row and enqueues nothing. Delivering one that is still unprocessed enqueues it again, which recovers a job lost between storing the event and enqueuing it (the queue lives in another database, so the two cannot commit together); the claim makes a second run do nothing.

**Out-of-order events are absorbed by the state machine.** Every status change goes through `Order#transition_to!`, which only moves forward along the allowed transitions and is itself a conditional UPDATE. A `payment_failed` from an earlier attempt that arrives after `succeeded` finds the order already paid and is recorded as `stale`. A full `charge.refunded` that arrives before `payment_intent.succeeded` marks the order paid and then refunded, because a refund proves the payment happened; the late `succeeded` is then stale. Details that do not change the status (card brand and last four, from `charge.succeeded` or from the failed attempt) are written whenever they arrive.

**An event for an unknown order is acknowledged, not retried.** It is logged as a warning and stored with the outcome `unknown_order`. Retrying cannot make the order appear: such events come from another environment sharing the Stripe account, or from test events sent from the dashboard. Answering with an error would only make Stripe retry it for three days and eventually disable the endpoint.

**What is kept from an event is only what the shop acts on**: the PaymentIntent id, the card brand and last four digits, the decline message, and refund flags (`stripe_events.facts`). The raw payload (billing name, address, email, card fingerprint, expiry date) is dropped on arrival. It does not reach the logs either: the endpoint reads the body only as raw bytes to verify and parse it, and never lets Rails parse it into request params, so neither the `Parameters:` line of the request log nor Rails' parse-error message (which prints the whole body at debug level) can contain it. The request log gets one line with the event id and type; the job is enqueued with the stored event's id (a GlobalID), so Active Job's "with arguments" lines and the rows Solid Queue keeps carry no payload either, and a failing job's retry message names the error, not the event's data. `spec/requests/stripe_webhook_logging_spec.rb` checks this at the debug and info levels. The order keeps the brand and last four, so the order page never calls Stripe. The card number never reaches this app at all: the Payment Element sends it from the browser to Stripe.

Handled events: `payment_intent.succeeded` (paid: stock committed, cart emptied), `payment_intent.payment_failed` (failed, stock still held so the buyer can try another card), `payment_intent.canceled` (canceled, stock released), `charge.succeeded` (card details), `charge.refunded` (refunded when fully refunded; a partial refund is logged and leaves the status). Anything else is stored as `ignored`.

## Alternatives considered

- **Trust the browser's result.** No extra moving parts, but an order would stay unpaid whenever the tab closes after paying, and a crafted request could mark an order paid.
- **Process the event inside the request.** Simpler, but a slow database or a bug turns into Stripe timeouts and retries, and the work is not retried on our side when it fails.
- **Fetch the PaymentIntent from Stripe on each event (or on each order page view)** to get the "current" truth. It removes ordering questions, but adds a Stripe call (and a failure mode) to every event or page view, and the forward-only state machine already makes ordering harmless.
- **Order events by their `created` timestamp.** Stripe's timestamps have one-second resolution and events created in the same second are common, so they cannot order a payment's events reliably; the allowed transitions can.
- **Store the full payload for debugging.** Useful, but it keeps personal data the shop has no use for; the Stripe dashboard keeps every event for 30 days anyway.

## Consequences

- A paid order shows as paid a moment after Stripe's webhook arrives, not when the browser finishes; the confirmation page has to wait for it (polling, #13).
- A payment that succeeds for an order already expired or cancelled cannot happen in normal operation (the sweep cancels the PaymentIntent before expiring the order, ADR-0002). If it ever does, the event is logged as an error for a manual refund.
- Webhooks need `STRIPE_WEBHOOK_SECRET`. Without it the endpoint answers 503, so Stripe keeps retrying instead of losing the events.
