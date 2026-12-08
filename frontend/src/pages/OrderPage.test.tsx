import { act, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { http, HttpResponse } from 'msw'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import type { Order } from '../api/orders'
import { formatTime } from '../lib/format'
import { POLL_INTERVAL_MS, POLL_TIMEOUT_MS } from '../orders/useOrderStatus'
import { axeViolations } from '../test/axe'
import { orderFixture } from '../test/fixtures'
import { renderApp } from '../test/render'
import { apiUrl, server } from '../test/server'

const TOKEN = orderFixture().token

/** Serves the order with each status in turn, then keeps the last one. */
function serveOrder(...versions: Order[]) {
  let reads = 0
  server.use(
    http.get(apiUrl(`/orders/${TOKEN}`), () => {
      const order = versions[Math.min(reads, versions.length - 1)]
      reads += 1
      return HttpResponse.json({ order })
    }),
  )
  return { reads: () => reads }
}

function renderOrderPage(search = '') {
  const view = renderApp(`/orders/${TOKEN}${search}`)
  // Polling runs on fake timers; user events must advance them too.
  return { ...view, user: userEvent.setup({ advanceTimers: vi.advanceTimersByTime.bind(vi) }) }
}

async function wait(ms: number) {
  await act(async () => {
    await vi.advanceTimersByTimeAsync(ms)
  })
}

const paid = orderFixture({
  status: 'paid',
  paidAt: '2026-12-06T14:18:00Z',
  reservedUntil: null,
  payment: { brand: 'visa', last4: '4242' },
})

beforeEach(() => {
  vi.useFakeTimers({ shouldAdvanceTime: true })
})

afterEach(() => {
  vi.useRealTimers()
})

describe('Order page', () => {
  it('waits for the webhook while the payment is unconfirmed, then shows it paid', async () => {
    const order = serveOrder(orderFixture(), orderFixture(), paid)
    renderOrderPage()

    expect(
      await screen.findByRole('heading', { name: 'Confirming your payment…' }),
    ).toBeInTheDocument()
    await wait(POLL_INTERVAL_MS)
    expect(screen.getByRole('heading', { name: 'Confirming your payment…' })).toBeInTheDocument()
    await wait(POLL_INTERVAL_MS)

    expect(
      await screen.findByRole('heading', { name: 'Thank you, your order is confirmed' }),
    ).toBeInTheDocument()
    expect(screen.getByText('Visa ending in 4242')).toBeInTheDocument()
    expect(order.reads()).toBe(3)

    await wait(POLL_INTERVAL_MS * 3)
    expect(order.reads()).toBe(3) // a settled order is not polled any more
  })

  it('stops after a minute with a clear message, and can check again', async () => {
    const order = serveOrder(orderFixture())
    const { user } = renderOrderPage()
    await screen.findByRole('heading', { name: 'Confirming your payment…' })

    await wait(POLL_TIMEOUT_MS)

    expect(
      await screen.findByRole('heading', { name: "We haven't had the confirmation yet" }),
    ).toBeInTheDocument()
    expect(screen.getByRole('status')).toHaveTextContent(
      `Your coffee stays reserved until ${formatTime('2026-12-06T14:32:00Z')}.`,
    )
    const readsAtTimeout = order.reads()
    await wait(POLL_INTERVAL_MS * 3)
    expect(order.reads()).toBe(readsAtTimeout)

    serveOrder(paid)
    await user.click(screen.getByRole('button', { name: 'Check again' }))
    expect(
      await screen.findByRole('heading', { name: 'Thank you, your order is confirmed' }),
    ).toBeInTheDocument()
  })

  it('shows the order, the delivery address and the card once paid', async () => {
    serveOrder(paid)
    renderOrderPage()

    expect(
      await screen.findByRole('heading', { name: 'Thank you, your order is confirmed' }),
    ).toBeInTheDocument()
    const line = screen.getByRole('listitem', { name: 'Huila Pitalito, Whole bean, 250 g' })
    expect(line).toHaveTextContent('€29.00')
    expect(screen.getByText('Total').nextSibling).toHaveTextContent('€33.90')
    expect(screen.getByText(/Rua das Flores 12/)).toHaveTextContent('Portugal')
    expect(screen.getByText('Visa ending in 4242')).toBeInTheDocument()
  })

  it('empties the cart in the header once the order is paid', async () => {
    let cartItems = 2
    server.use(
      http.get(apiUrl('/cart'), () =>
        HttpResponse.json({ cart: { items: [], itemCount: cartItems, subtotalCents: 0 } }),
      ),
    )
    serveOrder(orderFixture(), paid)
    renderOrderPage()
    expect(await screen.findByRole('button', { name: 'Cart, 2 items' })).toBeInTheDocument()

    cartItems = 0 // the webhook emptied it on the server
    await wait(POLL_INTERVAL_MS)

    expect(await screen.findByRole('button', { name: 'Cart, 0 items' })).toBeInTheDocument()
  })

  it('says why a payment did not go through', async () => {
    serveOrder(orderFixture({ status: 'failed', failureMessage: 'Your card was declined.' }))
    renderOrderPage()

    const alert = await screen.findByRole('alert')
    expect(alert).toHaveTextContent("The payment didn't go through")
    expect(alert).toHaveTextContent('Your card was declined. Nothing was charged.')
    expect(screen.getByRole('link', { name: 'Try again' })).toHaveAttribute('href', '/checkout')
  })

  it('keeps waiting on a failed order when the buyer just paid with another card', async () => {
    // The first card's decline marked the order failed; the second card's
    // webhook has not arrived yet when the page first loads.
    const declined = orderFixture({ status: 'failed', failureMessage: 'Your card was declined.' })
    const order = serveOrder(declined, declined, paid)
    renderOrderPage('?redirect_status=succeeded')

    expect(
      await screen.findByRole('heading', { name: 'Confirming your payment…' }),
    ).toBeInTheDocument()
    expect(screen.queryByText("The payment didn't go through")).not.toBeInTheDocument()
    await wait(POLL_INTERVAL_MS * 2)

    expect(
      await screen.findByRole('heading', { name: 'Thank you, your order is confirmed' }),
    ).toBeInTheDocument()
    expect(order.reads()).toBe(3)
  })

  it('explains an order that expired before it was paid', async () => {
    serveOrder(orderFixture({ status: 'expired', reservedUntil: null }))
    renderOrderPage()

    expect(await screen.findByRole('heading', { name: 'This order expired' })).toBeInTheDocument()
    expect(screen.getByText(/the coffee went back on the shelf/)).toBeInTheDocument()
  })

  it('says the order does not exist for an unknown token', async () => {
    server.use(
      http.get(apiUrl('/orders/nope'), () =>
        HttpResponse.json(
          { error: { code: 'not_found', message: 'Order not found' } },
          { status: 404 },
        ),
      ),
    )
    renderApp('/orders/nope')

    expect(await screen.findByText("We couldn't find that order.")).toBeInTheDocument()
  })

  it('has no detectable accessibility violations while waiting and once paid', async () => {
    serveOrder(orderFixture(), paid)
    const { container } = renderOrderPage()
    await screen.findByRole('heading', { name: 'Confirming your payment…' })
    expect(await axeViolations(container)).toEqual([])

    await wait(POLL_INTERVAL_MS)
    await screen.findByRole('heading', { name: 'Thank you, your order is confirmed' })
    expect(await axeViolations(container)).toEqual([])
  })
})
