import { isStripeTestMode } from '../config'

/**
 * Tells every visitor that this is a demo on Stripe's test mode and which card
 * to pay with, before they reach the payment form. Hidden when the shop has
 * no test key (no payments at all, or live payments).
 */
export function TestModeBanner() {
  if (!isStripeTestMode()) return null

  return (
    <aside aria-label="Test mode" className="bg-amber-100 px-6 py-2 text-center text-sm text-amber-950">
      Demo shop in Stripe test mode: nothing is charged and nothing ships. Pay with the test card{' '}
      <span className="whitespace-nowrap font-mono font-semibold">4242 4242 4242 4242</span>, any
      future expiry date and any security code.
    </aside>
  )
}
