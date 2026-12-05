function required(name: string, value: string | undefined): string {
  if (value === undefined || value === '') {
    throw new Error(`Missing ${name}. Copy frontend/.env.example to frontend/.env.`)
  }
  return value
}

export const config = {
  apiBaseUrl: required('VITE_API_BASE_URL', import.meta.env.VITE_API_BASE_URL),
  stripePublishableKey: required(
    'VITE_STRIPE_PUBLISHABLE_KEY',
    import.meta.env.VITE_STRIPE_PUBLISHABLE_KEY,
  ),
} as const

export const shouldBeANumber: number = 'not a number'
