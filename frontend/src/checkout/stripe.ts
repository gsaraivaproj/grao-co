import { loadStripe, type Stripe } from '@stripe/stripe-js'
import { useQuery } from '@tanstack/react-query'
import { stripePublishableKey } from '../config'

/**
 * Loads Stripe.js once per page (it comes from js.stripe.com, as Stripe
 * requires for PCI compliance). Card details are typed into Stripe's own
 * iframe and go from the browser to Stripe; this app never sees them.
 */
export function useStripeLoader() {
  const key = stripePublishableKey()
  return useQuery<Stripe>({
    queryKey: ['stripe', key],
    enabled: key !== null,
    staleTime: Infinity,
    gcTime: Infinity,
    retry: false,
    queryFn: async () => {
      const stripe = key ? await loadStripe(key) : null
      if (!stripe) throw new Error('Stripe.js did not load')
      return stripe
    },
  })
}
