import type { ReactNode } from 'react'
import { Link, useParams, useSearchParams } from 'react-router'
import type { Order } from '../api/orders'
import { isNotFound } from '../api/client'
import { countryName } from '../checkout/countries'
import { OrderLines } from '../checkout/OrderLines'
import { LoadError, Loading } from '../components/StatusMessages'
import { formatTime } from '../lib/format'
import { useOrderStatus } from '../orders/useOrderStatus'
import { NotFoundPage } from './NotFoundPage'

export function OrderPage() {
  const { token = '' } = useParams()
  const [search] = useSearchParams()
  const { query, waiting, timedOut, checkAgain } = useOrderStatus(token, {
    paymentSucceeded: search.get('redirect_status') === 'succeeded',
  })

  if (query.isPending) return <Loading label="Loading your order…" />
  if (query.isError && !query.data) {
    if (isNotFound(query.error)) return <NotFoundPage message="We couldn't find that order." />
    return (
      <LoadError
        message="We couldn't load your order."
        onRetry={() => {
          void query.refetch()
        }}
      />
    )
  }
  const order = query.data

  return (
    <div className="mx-auto max-w-2xl">
      <StatusBanner
        order={order}
        waiting={waiting}
        timedOut={timedOut}
        onCheckAgain={checkAgain}
      />
      <section
        aria-labelledby="order-lines-title"
        className="mt-8 rounded-2xl bg-white p-6 ring-1 ring-stone-200"
      >
        <h2 id="order-lines-title" className="mb-2 text-lg font-semibold">
          Your order
        </h2>
        <OrderLines
          items={order.items}
          subtotalCents={order.subtotalCents}
          shippingCents={order.shippingCents}
          totalCents={order.totalCents}
        />
      </section>
      <section aria-labelledby="delivery-title" className="mt-6 grid gap-6 sm:grid-cols-2">
        <div>
          <h2 id="delivery-title" className="font-semibold">
            Delivery
          </h2>
          <address className="mt-1 not-italic text-stone-700">
            {order.shipping.name}
            <br />
            {order.shipping.line1}
            {order.shipping.line2 && (
              <>
                <br />
                {order.shipping.line2}
              </>
            )}
            <br />
            {order.shipping.postalCode} {order.shipping.city}
            <br />
            {countryName(order.shipping.country)}
          </address>
        </div>
        <div>
          <h2 className="font-semibold">Contact</h2>
          <p className="mt-1 text-stone-700">{order.email}</p>
          {order.payment && (
            <>
              <h2 className="mt-4 font-semibold">Payment</h2>
              <p className="mt-1 text-stone-700">
                {brandLabel(order.payment.brand)} ending in {order.payment.last4}
              </p>
            </>
          )}
        </div>
      </section>
      <Link to="/" className="btn-secondary mt-8">
        Back to the shop
      </Link>
    </div>
  )
}

function StatusBanner({
  order,
  waiting,
  timedOut,
  onCheckAgain,
}: {
  order: Order
  waiting: boolean
  timedOut: boolean
  onCheckAgain: () => void
}) {
  // Waiting covers "failed" too right after a retry with another card succeeded.
  const status = waiting ? 'awaiting_payment' : order.status
  switch (status) {
    case 'pending':
    case 'awaiting_payment':
      if (timedOut) {
        return (
          <Banner tone="warning" title="We haven't had the confirmation yet" live="polite">
            <p>
              Your bank or Stripe is taking longer than usual. If you paid, there is nothing more to
              do: the order is confirmed as soon as the payment arrives.
              {order.reservedUntil && (
                <> Your coffee stays reserved until {formatTime(order.reservedUntil)}.</>
              )}{' '}
              Bookmark this page to check later.
            </p>
            <button type="button" className="btn-secondary mt-3" onClick={onCheckAgain}>
              Check again
            </button>
          </Banner>
        )
      }
      return (
        <Banner tone="info" title="Confirming your payment…" live="polite" busy>
          <p>We're waiting for the confirmation from the bank. This usually takes a few seconds.</p>
        </Banner>
      )
    case 'paid':
      return (
        <Banner tone="success" title="Thank you, your order is confirmed" live="polite">
          <p>We'll roast and pack it shortly. A confirmation goes to {order.email}.</p>
        </Banner>
      )
    case 'failed':
      return (
        <Banner tone="error" title="The payment didn't go through" live="assertive">
          <p>
            {order.failureMessage ?? 'Your bank declined the payment.'} Nothing was charged.
          </p>
          <Link to="/checkout" className="btn-secondary mt-3">
            Try again
          </Link>
        </Banner>
      )
    case 'expired':
      return (
        <Banner tone="error" title="This order expired" live="assertive">
          <p>It wasn't paid in time, so the coffee went back on the shelf. Nothing was charged.</p>
        </Banner>
      )
    case 'canceled':
      return (
        <Banner tone="error" title="This order was cancelled" live="assertive">
          <p>Nothing was charged.</p>
        </Banner>
      )
    case 'refunded':
      return (
        <Banner tone="info" title="This order was refunded" live="polite">
          <p>The full amount went back to your card. It can take a few days to show.</p>
        </Banner>
      )
  }
}

const TONES = {
  info: 'bg-stone-100 text-stone-900',
  success: 'bg-emerald-50 text-emerald-900',
  warning: 'bg-amber-50 text-amber-900',
  error: 'bg-red-50 text-red-900',
} as const

function Banner({
  tone,
  title,
  live,
  busy = false,
  children,
}: {
  tone: keyof typeof TONES
  title: string
  live: 'polite' | 'assertive'
  busy?: boolean
  children: ReactNode
}) {
  return (
    <div
      role={live === 'assertive' ? 'alert' : 'status'}
      aria-busy={busy}
      className={`rounded-2xl p-6 ${TONES[tone]}`}
    >
      <h1 className="text-2xl font-semibold">{title}</h1>
      <div className="mt-2">{children}</div>
    </div>
  )
}

const BRANDS: Record<string, string> = {
  visa: 'Visa',
  mastercard: 'Mastercard',
  amex: 'American Express',
  discover: 'Discover',
  jcb: 'JCB',
  diners: 'Diners Club',
  unionpay: 'UnionPay',
  cartes_bancaires: 'Cartes Bancaires',
}

function brandLabel(brand: string): string {
  return BRANDS[brand] ?? 'Card'
}
