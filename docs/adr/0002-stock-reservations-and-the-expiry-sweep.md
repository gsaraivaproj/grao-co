# ADR-0002: Stock reservations, released by a recurring sweep

- Status: accepted
- Date: 2026-12-06

## Context

A checkout has to hold the bags it is about to sell while the buyer types a card number and, sometimes, passes a 3-D Secure challenge. If nobody pays, the stock must come back on its own, or a few abandoned checkouts would show the shop as sold out.

Two things can go wrong:

- **Overselling.** Two buyers reach the last bag at the same moment and both get it.
- **Releasing twice.** Expiry and a payment failure (or two workers) both give the same stock back, and the shop ends up with bags it does not have.

## Decision

**Taking stock is one conditional UPDATE per variant:**

```sql
UPDATE variants SET stock = stock - :n WHERE id = :id AND stock >= :n
```

If it updates no row, there is not enough stock and the whole checkout rolls back. PostgreSQL serialises the two updates on the row, and the second one re-checks `stock >= :n` against the committed value, so the database decides who gets the last bag. The row lock lasts for that statement's transaction (milliseconds), never while the buyer is paying. A check constraint (`stock >= 0`) backs it up. Variants are always updated in id order, so two checkouts that share variants lock them in the same order and cannot deadlock.

**A reservation ends once.** It is released (stock goes back) or committed (paid), and both are claimed with a conditional UPDATE on the reservation row (`... WHERE id = :id AND released_at IS NULL AND committed_at IS NULL`). Only the caller whose UPDATE matched gives the stock back; anyone else gets `false` and does nothing. A check constraint forbids a reservation that is both released and committed.

**Expiry is a recurring sweep, not one scheduled job per checkout.** `ReleaseExpiredReservationsJob` runs every minute (Solid Queue recurring task) and releases every active reservation whose `expires_at` (15 minutes after checkout) has passed. A partial index on `expires_at` for active rows keeps that query cheap.

## Alternatives considered

- **One job per checkout, scheduled for `expires_at`.** Common, and it releases on the second. But the job queue becomes part of the data: a job lost in a deploy, a failed enqueue after the checkout committed, or a queue cleared by hand leaves stock held forever, and nothing would notice. Changing the expiry means rescheduling jobs; paying means cancelling one (or making it check and do nothing). The sweep keeps the truth in one place, the `reservations` table, and repairs itself: whatever is overdue is released on the next run, including anything missed while the app was down.
- **`SELECT ... FOR UPDATE` on the variants for the whole checkout.** Correct, but the locks would be held across the call to Stripe, and two checkouts locking rows in different orders can deadlock. The conditional update needs no explicit lock at all.
- **Optimistic locking (`lock_version`) on variants.** Turns a race into retries; the conditional update has no retry loop and no false conflicts when there is enough stock for both buyers.
- **Not reserving at all, and decrementing on payment.** Simpler, but two buyers could pay for one bag and one would need a refund.

## Consequences

- A reservation can live up to a minute past its 15 minutes before the stock comes back. For a coffee shop that is fine; the interval is one line in `config/recurring.yml`.
- The sweep must be idempotent and safe to run in parallel with itself and with payment handling. It is, because every release goes through the same conditional claim; the specs run the races with real threads.
- The scheduler has to run. In production and in `bin/dev` it runs inside Puma (`SOLID_QUEUE_IN_PUMA`); development keeps Solid Queue in its own database, as production does.
