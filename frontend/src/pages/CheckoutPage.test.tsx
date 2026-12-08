import { screen, waitFor, within } from '@testing-library/react'
import { http, HttpResponse } from 'msw'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { CheckoutDetails } from '../api/orders'
import { axeViolations } from '../test/axe'
import { CartBackend } from '../test/cartBackend'
import { huila, orderFixture } from '../test/fixtures'
import { renderApp } from '../test/render'
import { apiUrl, server } from '../test/server'
import { fakeStripe, paymentFailed, paymentSucceeded } from '../test/stripe'

vi.mock('@stripe/stripe-js', () => import('../test/stripe'))
vi.mock('@stripe/react-stripe-js', () => import('../test/stripe'))

const order = orderFixture()

function setup({ checkout }: { checkout?: () => Response } = {}) {
  const backend = new CartBackend([huila])
  const wholeBean = huila.variants[0]
  if (!wholeBean) throw new Error('fixture variant missing')
  backend.seed(wholeBean.id, 2)
  const sent: CheckoutDetails[] = []
  server.use(
    ...backend.handlers(),
    http.post(apiUrl('/checkout'), async ({ request }) => {
      sent.push((await request.json()) as CheckoutDetails)
      return (
        checkout?.() ??
        HttpResponse.json(
          { order, payment: { clientSecret: 'pi_test_1_secret_test' } },
          { status: 201 },
        )
      )
    }),
    http.get(apiUrl(`/orders/${order.token}`), () => HttpResponse.json({ order })),
  )
  return { backend, sent, ...renderApp('/checkout') }
}

async function fillAndContinue(user: ReturnType<typeof renderApp>['user']) {
  await user.type(await screen.findByLabelText('Email'), 'ana@example.com')
  await user.type(screen.getByLabelText('Full name'), 'Ana Ribeiro')
  await user.type(screen.getByLabelText('Street and number'), 'Rua das Flores 12')
  await user.type(screen.getByLabelText('Apartment, floor (optional)'), '3.º esq.')
  await user.type(screen.getByLabelText('Postal code'), '4050-262')
  await user.type(screen.getByLabelText('Town or city'), 'Porto')
  await user.click(screen.getByRole('button', { name: 'Continue to payment' }))
}

afterEach(() => {
  vi.unstubAllEnvs()
})

describe('Checkout page', () => {
  it('asks for delivery details next to the cart, with the subtotal from the server', async () => {
    setup()

    expect(await screen.findByRole('heading', { level: 1, name: 'Checkout' })).toBeInTheDocument()
    const summary = screen.getByRole('region', { name: 'Your order' })
    expect(await within(summary).findByText('2 × Huila Pitalito')).toBeInTheDocument()
    expect(within(summary).getByText('Subtotal').nextSibling).toHaveTextContent('€29.00')
    expect(screen.getByRole('form', { name: 'Delivery details' })).toBeInTheDocument()
  })

  it('creates the order and shows the payment form with the server’s total', async () => {
    const { user, sent } = setup()

    await fillAndContinue(user)

    expect(await screen.findByRole('group', { name: 'Card details' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Pay €33.90' })).toBeEnabled()
    const summary = screen.getByRole('region', { name: 'Your order' })
    expect(within(summary).getByText('Shipping').nextSibling).toHaveTextContent('€4.90')
    expect(within(summary).getByText('Total').nextSibling).toHaveTextContent('€33.90')
    expect(sent).toEqual([
      {
        email: 'ana@example.com',
        shipping: {
          name: 'Ana Ribeiro',
          line1: 'Rua das Flores 12',
          line2: '3.º esq.',
          city: 'Porto',
          postalCode: '4050-262',
          country: 'PT',
        },
      },
    ])
    expect(JSON.stringify(sent)).not.toMatch(/cents|price|total/i)
  })

  it('hands over to the order page once Stripe accepts the card', async () => {
    fakeStripe.confirmPayment.mockImplementation(paymentSucceeded)
    const { user, location } = setup()
    await fillAndContinue(user)

    await user.click(await screen.findByRole('button', { name: 'Pay €33.90' }))

    expect(
      await screen.findByRole('heading', { name: 'Confirming your payment…' }),
    ).toBeInTheDocument()
    expect(location()).toBe(`/orders/${order.token}?redirect_status=succeeded`)
    expect(fakeStripe.confirmPayment).toHaveBeenCalledWith(
      expect.objectContaining({
        redirect: 'if_required',
        confirmParams: { return_url: `${window.location.origin}/orders/${order.token}` },
      }),
    )
  })

  it('stays on the payment step after a declined card, so another can be tried', async () => {
    fakeStripe.confirmPayment
      .mockImplementationOnce(() =>
        paymentFailed({
          type: 'card_error',
          code: 'card_declined',
          decline_code: 'generic_decline',
        }),
      )
      .mockImplementationOnce(paymentSucceeded)
    const { user, location } = setup()
    await fillAndContinue(user)

    await user.click(await screen.findByRole('button', { name: 'Pay €33.90' }))

    expect(await screen.findByRole('alert')).toHaveTextContent(
      'Your card was declined. Try another card, or ask your bank why.',
    )
    expect(location()).toBe('/checkout')

    await user.click(screen.getByRole('button', { name: 'Pay €33.90' }))
    await waitFor(() => {
      expect(location()).toBe(`/orders/${order.token}?redirect_status=succeeded`)
    })
  })

  it('explains a 3-D Secure check that the bank did not confirm', async () => {
    fakeStripe.confirmPayment.mockImplementation(() =>
      paymentFailed({
        type: 'invalid_request_error',
        code: 'payment_intent_authentication_failure',
      }),
    )
    const { user } = setup()
    await fillAndContinue(user)

    await user.click(await screen.findByRole('button', { name: 'Pay €33.90' }))

    expect(await screen.findByRole('alert')).toHaveTextContent(
      "Your bank couldn't confirm the payment (3-D Secure). Try again, or use another card.",
    )
  })

  it('says which coffee ran out during checkout and refreshes the cart', async () => {
    const { user, backend } = setup({
      checkout: () =>
        HttpResponse.json(
          {
            error: {
              code: 'insufficient_stock',
              message: 'Huila Pitalito (Whole bean, 250 g) sold out while you were checking out',
            },
          },
          { status: 409 },
        ),
    })
    await fillAndContinue(user)

    expect(await screen.findByRole('alert')).toHaveTextContent(
      'Huila Pitalito (Whole bean, 250 g) sold out while you were checking out. ' +
        "We've updated your cart.",
    )
    await waitFor(() => {
      const cartReads = backend.requests.filter((request) => request === 'GET /cart')
      expect(cartReads.length).toBeGreaterThan(1)
    })
    await user.click(screen.getByRole('button', { name: 'Review your cart' }))
    expect(screen.getByRole('dialog', { name: 'Your cart' })).toBeInTheDocument()
  })

  it('says nothing was charged when the payment provider is unreachable', async () => {
    const { user } = setup({
      checkout: () =>
        HttpResponse.json(
          { error: { code: 'payments_unavailable', message: 'down' } },
          { status: 503 },
        ),
    })
    await fillAndContinue(user)

    expect(await screen.findByRole('alert')).toHaveTextContent(
      "We couldn't reach the payment provider. Nothing was charged; please try again.",
    )
    expect(screen.getByRole('button', { name: 'Continue to payment' })).toBeEnabled()
  })

  it('says how long to wait when the server limits checkouts', async () => {
    const { user } = setup({
      checkout: () =>
        HttpResponse.json(
          {
            error: {
              code: 'rate_limited',
              message: 'Too many requests. Please wait 42 seconds and try again.',
            },
          },
          { status: 429 },
        ),
    })
    await fillAndContinue(user)

    expect(await screen.findByRole('alert')).toHaveTextContent(
      'Too many requests. Please wait 42 seconds and try again. Nothing was charged.',
    )
    expect(screen.getByRole('button', { name: 'Continue to payment' })).toBeEnabled()
  })

  it('says payments are not set up when there is no Stripe key, not a dead form', async () => {
    vi.stubEnv('VITE_STRIPE_PUBLISHABLE_KEY', '')
    setup()

    expect(
      await screen.findByRole('heading', { name: 'Payments are not set up here' }),
    ).toBeInTheDocument()
    expect(screen.queryByRole('form', { name: 'Delivery details' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Continue to payment' })).toBeNull()
  })

  it('treats the placeholder key from .env.example as no key', async () => {
    vi.stubEnv('VITE_STRIPE_PUBLISHABLE_KEY', 'pk_test_replace_me')
    setup()

    expect(
      await screen.findByRole('heading', { name: 'Payments are not set up here' }),
    ).toBeInTheDocument()
  })

  it('sends a visitor with an empty cart back to the coffees', async () => {
    renderApp('/checkout')

    expect(await screen.findByText('Your cart is empty.')).toBeInTheDocument()
    expect(screen.getByRole('link', { name: 'Browse coffees' })).toHaveAttribute('href', '/')
  })

  it('has no detectable accessibility violations on either step', async () => {
    const { user, container } = setup()
    await screen.findByRole('form', { name: 'Delivery details' })
    expect(await axeViolations(container)).toEqual([])

    await fillAndContinue(user)
    await screen.findByRole('button', { name: 'Pay €33.90' })
    expect(await axeViolations(container)).toEqual([])
  })
})
