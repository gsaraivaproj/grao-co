import {
  Elements,
  PaymentElement,
  useElements,
  useStripe,
} from '@stripe/react-stripe-js'
import type { Stripe } from '@stripe/stripe-js'
import { useState, type SubmitEvent } from 'react'
import type { Order } from '../api/orders'
import { LoadError, Loading } from '../components/StatusMessages'
import { formatPrice, formatTime } from '../lib/format'
import { paymentErrorMessage } from './messages'
import { useStripeLoader } from './stripe'

/**
 * Stripe's Payment Element for an order already created on the server. A
 * declined card leaves the buyer here to try another one on the same
 * PaymentIntent; a successful one hands over to the order page, which waits
 * for Stripe's webhook to confirm it.
 */
export function PaymentStep({
  order,
  clientSecret,
  onPaid,
}: {
  order: Order
  clientSecret: string
  onPaid: () => void
}) {
  const stripe = useStripeLoader()

  if (stripe.isPending) return <Loading label="Loading the secure payment form…" />
  if (stripe.isError) {
    return (
      <LoadError
        message={
          "We couldn't load the payment form. Check your connection (or an ad blocker) " +
          'and try again.'
        }
        onRetry={() => {
          void stripe.refetch()
        }}
      />
    )
  }
  return (
    <Elements
      stripe={stripe.data}
      options={{
        clientSecret,
        appearance: {
          theme: 'stripe',
          variables: { colorPrimary: '#1c1917', borderRadius: '8px' },
        },
      }}
    >
      <PaymentForm order={order} stripe={stripe.data} onPaid={onPaid} />
    </Elements>
  )
}

function PaymentForm({
  order,
  stripe,
  onPaid,
}: {
  order: Order
  stripe: Stripe
  onPaid: () => void
}) {
  const elements = useElements()
  const ready = useStripe() !== null && elements !== null
  const [elementReady, setElementReady] = useState(false)
  const [paying, setPaying] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const heldUntil = order.reservedUntil && formatTime(order.reservedUntil)

  const pay = async (event: SubmitEvent) => {
    event.preventDefault()
    if (!elements) return
    setPaying(true)
    setError(null)
    const result = await stripe.confirmPayment({
      elements,
      // Only used if the bank insists on a full-page redirect instead of a pop-up.
      confirmParams: { return_url: `${window.location.origin}/orders/${order.token}` },
      redirect: 'if_required',
    })
    setPaying(false)
    if (result.error) {
      setError(paymentErrorMessage(result.error))
      return
    }
    onPaid()
  }

  return (
    <form
      onSubmit={(event) => {
        void pay(event)
      }}
      aria-label="Payment"
      className="space-y-4"
    >
      <p className="text-sm text-stone-600">
        {heldUntil && <>Your coffee is reserved until {heldUntil}. </>}
        Your bank may ask you to confirm the payment (3-D Secure).
      </p>
      <PaymentElement
        onReady={() => {
          setElementReady(true)
        }}
      />
      {error && (
        <p role="alert" className="rounded-lg bg-red-50 p-3 text-red-800">
          {error}
        </p>
      )}
      <button
        type="submit"
        className="btn-primary w-full"
        disabled={!ready || !elementReady || paying}
      >
        {paying ? 'Paying…' : `Pay ${formatPrice(order.totalCents)}`}
      </button>
    </form>
  )
}
