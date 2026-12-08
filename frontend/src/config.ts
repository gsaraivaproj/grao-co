function required(name: string, value: string | undefined): string {
  if (value === undefined || value === '') {
    throw new Error(`Missing ${name}. Copy frontend/.env.example to frontend/.env.`)
  }
  return value
}

export const config = {
  apiBaseUrl: required('VITE_API_BASE_URL', import.meta.env.VITE_API_BASE_URL),
} as const

/**
 * The Stripe publishable key, or null when this copy of the shop has none
 * (empty, or still the placeholder from .env.example). The shop runs without
 * it; checkout then says payments are not set up instead of failing.
 */
export function stripePublishableKey(): string | null {
  const key = import.meta.env.VITE_STRIPE_PUBLISHABLE_KEY?.trim() ?? ''
  if (!key.startsWith('pk_') || key === 'pk_test_replace_me') return null
  return key
}

/**
 * True when payments go to Stripe's test mode (a pk_test_ key), where only
 * Stripe's test cards work and nothing is charged. The shop then says so on
 * every page, with the card to use.
 */
export function isStripeTestMode(): boolean {
  return stripePublishableKey()?.startsWith('pk_test_') ?? false
}
