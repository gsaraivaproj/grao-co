import type { StripeError } from '@stripe/stripe-js'
import { ApiError } from '../api/client'

/** What to tell the buyer when Stripe refuses a payment in the browser. */
export function paymentErrorMessage(error: StripeError): string {
  if (error.code === 'payment_intent_authentication_failure') {
    return "Your bank couldn't confirm the payment (3-D Secure). Try again, or use another card."
  }
  if (error.code === 'card_declined') {
    if (error.decline_code === 'insufficient_funds') {
      return 'Your card was declined for insufficient funds. Try another card.'
    }
    return 'Your card was declined. Try another card, or ask your bank why.'
  }
  if (error.code === 'expired_card') return 'Your card has expired. Try another card.'
  if (error.code === 'incorrect_cvc') return 'The security code is wrong. Check it and try again.'
  // Stripe writes these for the buyer (an incomplete card number, say).
  if ((error.type === 'card_error' || error.type === 'validation_error') && error.message) {
    return error.message
  }
  return "We couldn't take the payment. Please try again."
}

/** What to tell the buyer when starting the checkout fails on our side. */
export function checkoutErrorMessage(error: unknown): string {
  if (error instanceof ApiError) {
    switch (error.code) {
      case 'insufficient_stock':
        return `${error.message}. We've updated your cart.`
      case 'cart_empty':
        return 'Your cart is empty.'
      case 'invalid_order':
        return `Please check your details: ${error.message}.`
      case 'payments_not_configured':
        return 'Payments are not set up on this copy of the shop.'
      case 'payments_unavailable':
        return "We couldn't reach the payment provider. Nothing was charged; please try again."
      case 'rate_limited':
        return `${error.message} Nothing was charged.`
    }
  }
  return "We couldn't start the payment. Please try again."
}
