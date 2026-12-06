import type { Grind } from './catalog'
import { apiGet, apiSend } from './client'

export interface CartItem {
  id: number
  variantId: number
  sku: string
  productName: string
  productSlug: string
  imageUrl: string
  grind: Grind
  weightGrams: number
  unitPriceCents: number
  quantity: number
  lineTotalCents: number
  stock: number
  available: boolean
}

export interface Cart {
  items: CartItem[]
  itemCount: number
  subtotalCents: number
}

type CartResponse = { cart: Cart }

const unwrap = (response: CartResponse) => response.cart

export function fetchCart(signal?: AbortSignal): Promise<Cart> {
  return apiGet<CartResponse>('/cart', signal).then(unwrap)
}

export function addCartItem(variantId: number, quantity: number): Promise<Cart> {
  return apiSend<CartResponse>('POST', '/cart/items', { variantId, quantity }).then(unwrap)
}

export function updateCartItem(itemId: number, quantity: number): Promise<Cart> {
  return apiSend<CartResponse>('PATCH', `/cart/items/${String(itemId)}`, { quantity }).then(unwrap)
}

export function removeCartItem(itemId: number): Promise<Cart> {
  return apiSend<CartResponse>('DELETE', `/cart/items/${String(itemId)}`).then(unwrap)
}
