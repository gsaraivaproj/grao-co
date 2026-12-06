import type { Grind } from './catalog'
import { apiGet, apiSend } from './client'

export type OrderStatus =
  | 'pending'
  | 'awaiting_payment'
  | 'paid'
  | 'failed'
  | 'expired'
  | 'canceled'
  | 'refunded'

export interface OrderItem {
  productName: string
  productSlug: string
  imageUrl: string
  sku: string
  grind: Grind
  weightGrams: number
  unitPriceCents: number
  quantity: number
  lineTotalCents: number
}

export interface ShippingAddress {
  name: string
  line1: string
  line2: string | null
  city: string
  postalCode: string
  country: string
}

export interface Order {
  token: string
  status: OrderStatus
  email: string
  shipping: ShippingAddress
  items: OrderItem[]
  subtotalCents: number
  shippingCents: number
  totalCents: number
  currency: string
  payment: { brand: string; last4: string } | null
  failureMessage: string | null
  reservedUntil: string | null
  placedAt: string
  paidAt: string | null
}

/** What the buyer types. Lines, prices and the total come from the server. */
export interface CheckoutDetails {
  email: string
  shipping: Omit<ShippingAddress, 'line2'> & { line2: string }
}

export interface CheckoutStarted {
  order: Order
  payment: { clientSecret: string }
}

export function startCheckout(details: CheckoutDetails): Promise<CheckoutStarted> {
  return apiSend<CheckoutStarted>('POST', '/checkout', details)
}

export async function fetchOrder(token: string, signal?: AbortSignal): Promise<Order> {
  const body = await apiGet<{ order: Order }>(`/orders/${encodeURIComponent(token)}`, signal)
  return body.order
}

/** Still waiting for Stripe's webhook to say how the payment went. */
export function isAwaitingPayment(status: OrderStatus): boolean {
  return status === 'pending' || status === 'awaiting_payment'
}
