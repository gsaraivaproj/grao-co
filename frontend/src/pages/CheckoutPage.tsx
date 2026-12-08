import { useMutation, useQueryClient } from '@tanstack/react-query'
import { useState, type ReactNode } from 'react'
import { Link, useNavigate } from 'react-router'
import { startCheckout, type CheckoutStarted } from '../api/orders'
import { useCartDrawer } from '../cart/CartDrawerContext'
import { CART_KEY, useCart } from '../cart/useCart'
import { checkoutErrorMessage } from '../checkout/messages'
import { OrderLines } from '../checkout/OrderLines'
import { PaymentStep } from '../checkout/PaymentStep'
import { ShippingForm } from '../checkout/ShippingForm'
import { EmptyState, LoadError, Loading } from '../components/StatusMessages'
import { ApiError } from '../api/client'
import { stripePublishableKey } from '../config'
import { formatPrice, formatWeight, grindLabel } from '../lib/format'

/**
 * Two steps on one page: delivery details (which create the order and reserve
 * the stock on the server), then Stripe's Payment Element for that order.
 */
export function CheckoutPage() {
  const cart = useCart()
  const drawer = useCartDrawer()
  const navigate = useNavigate()
  const queryClient = useQueryClient()
  const [started, setStarted] = useState<CheckoutStarted | null>(null)
  const checkout = useMutation({
    mutationFn: startCheckout,
    onSuccess: setStarted,
    onError: (error) => {
      // Stock changed under the buyer: let the cart show which line and why.
      if (isStockError(error)) void queryClient.invalidateQueries({ queryKey: CART_KEY })
    },
  })
  const paymentsReady = stripePublishableKey() !== null

  if (started) {
    const { order } = started
    return (
      <CheckoutLayout
        aside={
          <OrderLines
            items={order.items}
            subtotalCents={order.subtotalCents}
            shippingCents={order.shippingCents}
            totalCents={order.totalCents}
          />
        }
      >
        <h2 className="mb-4 text-xl font-semibold">Payment</h2>
        <p className="mb-4 text-stone-700">
          Delivering to {order.shipping.name}, {order.shipping.city}. Confirmation goes to{' '}
          {order.email}.
        </p>
        <PaymentStep
          order={order}
          clientSecret={started.payment.clientSecret}
          onPaid={() => {
            // The same marker Stripe adds when it redirects back after a bank's page.
            void navigate(`/orders/${order.token}?redirect_status=succeeded`, { replace: true })
          }}
        />
      </CheckoutLayout>
    )
  }

  if (cart.query.isPending) return <Loading label="Loading your cart…" />
  if (cart.query.isError) {
    return (
      <LoadError
        message="We couldn't load your cart."
        onRetry={() => {
          void cart.query.refetch()
        }}
      />
    )
  }
  const { items, subtotalCents } = cart.query.data
  if (items.length === 0) {
    return (
      <EmptyState>
        <h1 className="text-2xl font-semibold text-stone-900">Checkout</h1>
        <p className="mt-2">Your cart is empty.</p>
        <Link to="/" className="btn-primary mt-6">
          Browse coffees
        </Link>
      </EmptyState>
    )
  }
  const unavailable = items.filter((item) => !item.available)

  return (
    <CheckoutLayout
      aside={
        <div>
          <ul className="divide-y divide-stone-200">
            {items.map((item) => (
              <li key={item.id} className="flex justify-between gap-4 py-3">
                <span>
                  {item.quantity} × {item.productName}
                  <span className="block text-sm text-stone-600">
                    {grindLabel(item.grind)} · {formatWeight(item.weightGrams)}
                  </span>
                </span>
                <span className="font-medium">{formatPrice(item.lineTotalCents)}</span>
              </li>
            ))}
          </ul>
          <div className="mt-4 flex justify-between border-t border-stone-200 pt-4 font-semibold">
            <span>Subtotal</span>
            <span>{formatPrice(subtotalCents)}</span>
          </div>
          <p className="mt-1 text-sm text-stone-600">Shipping is added on the next step.</p>
        </div>
      }
    >
      {!paymentsReady ? (
        <div role="status" className="rounded-lg bg-amber-50 p-4 text-amber-900">
          <h2 className="font-semibold">Payments are not set up here</h2>
          <p className="mt-1">
            This copy of the shop has no Stripe key, so it can't take payments. Your cart is
            saved. To try checkout, add Stripe test keys as described in the README.
          </p>
        </div>
      ) : unavailable.length > 0 ? (
        <div role="alert" className="rounded-lg bg-red-50 p-4 text-red-800">
          <p>Some coffee in your cart has run out since you added it.</p>
          <button type="button" className="btn-secondary mt-3" onClick={drawer.open}>
            Review your cart
          </button>
        </div>
      ) : (
        <>
          {checkout.isError && (
            <div role="alert" className="mb-5 rounded-lg bg-red-50 p-4 text-red-800">
              <p>{checkoutErrorMessage(checkout.error)}</p>
              {isStockError(checkout.error) && (
                <button type="button" className="btn-secondary mt-3" onClick={drawer.open}>
                  Review your cart
                </button>
              )}
            </div>
          )}
          <ShippingForm
            isSubmitting={checkout.isPending}
            onSubmit={(details) => {
              checkout.mutate(details)
            }}
          />
        </>
      )}
    </CheckoutLayout>
  )
}

function isStockError(error: unknown): boolean {
  return error instanceof ApiError && error.code === 'insufficient_stock'
}

function CheckoutLayout({ children, aside }: { children: ReactNode; aside: ReactNode }) {
  return (
    <div>
      <h1 className="mb-6 text-3xl font-semibold tracking-tight">Checkout</h1>
      <div className="grid gap-10 md:grid-cols-[3fr_2fr]">
        <section aria-label="Checkout steps">{children}</section>
        <section
          aria-labelledby="summary-title"
          className="rounded-2xl bg-white p-6 ring-1 ring-stone-200"
        >
          <h2 id="summary-title" className="mb-2 text-lg font-semibold">
            Your order
          </h2>
          {aside}
        </section>
      </div>
    </div>
  )
}
