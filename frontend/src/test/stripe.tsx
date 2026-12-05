import type { PaymentIntentResult } from '@stripe/stripe-js'
import { useEffect, type ReactNode } from 'react'
import { vi } from 'vitest'

/**
 * Stand-ins for @stripe/react-stripe-js and @stripe/stripe-js, so tests never
 * load Stripe.js from the network. A test file opts in with:
 *
 *   vi.mock('@stripe/stripe-js', () => import('../test/stripe'))
 *   vi.mock('@stripe/react-stripe-js', () => import('../test/stripe'))
 *
 * and decides what Stripe answers through `fakeStripe.confirmPayment`.
 */
export const fakeStripe = {
  confirmPayment: vi.fn<() => Promise<PaymentIntentResult>>(),
}

export const loadStripe = vi.fn(() => Promise.resolve(fakeStripe))

export function Elements({ children }: { children: ReactNode }) {
  return <>{children}</>
}

/** Stripe's iframe, reduced to something a test can see; it reports ready at once. */
export function PaymentElement({ onReady }: { onReady?: () => void }) {
  useEffect(() => {
    onReady?.()
  }, [onReady])
  return <div role="group" aria-label="Card details" />
}

export const useStripe = () => fakeStripe
export const useElements = () => ({})

export function paymentSucceeded(): Promise<PaymentIntentResult> {
  return Promise.resolve({ paymentIntent: { status: 'succeeded' } } as PaymentIntentResult)
}

export function paymentFailed(
  error: { type: string; code?: string; decline_code?: string; message?: string },
): Promise<PaymentIntentResult> {
  return Promise.resolve({ error } as PaymentIntentResult)
}
