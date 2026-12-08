import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useRef, useState, type RefObject } from 'react'
import { addCartItem, fetchCart, removeCartItem, updateCartItem, type Cart } from '../api/cart'
import { ApiError } from '../api/client'

export const CART_KEY = ['cart'] as const
const CART_WRITE = ['cart', 'write'] as const

export function cartErrorMessage(error: unknown): string {
  if (error instanceof ApiError) {
    if (error.code === 'insufficient_stock') return "We don't have that many bags left."
    if (error.status === 404) return 'That item is no longer in your cart.'
    // The server says how long to wait.
    if (error.code === 'rate_limited') return error.message
  }
  return "We couldn't update your cart. Please try again."
}

/**
 * Applies a change to the cached cart before the server answers and puts the
 * previous cart back if the server refuses it. Only quantities and lines are
 * changed optimistically: money (line totals, subtotal) always comes from the
 * server's answer.
 */
function useOptimisticCartWrite<Vars>(
  write: (vars: Vars) => Promise<Cart>,
  apply: (cart: Cart, vars: Vars) => Cart,
  onFailure: (message: string) => void,
  skippedResponseRef: RefObject<boolean>,
) {
  const queryClient = useQueryClient()
  const othersInFlight = () => queryClient.isMutating({ mutationKey: CART_WRITE }) > 1

  return useMutation({
    mutationKey: CART_WRITE,
    mutationFn: write,
    onMutate: async (vars) => {
      await queryClient.cancelQueries({ queryKey: CART_KEY })
      const previous = queryClient.getQueryData<Cart>(CART_KEY)
      if (previous) queryClient.setQueryData(CART_KEY, apply(previous, vars))
      return { previous }
    },
    onError: (error, _vars, context) => {
      if (context?.previous) queryClient.setQueryData(CART_KEY, context.previous)
      onFailure(cartErrorMessage(error))
    },
    onSuccess: (cart) => {
      // With several writes in flight, one response would overwrite the
      // others' optimistic state, so it is skipped and the cart refetched once
      // the last write settles.
      if (othersInFlight()) skippedResponseRef.current = true
      else queryClient.setQueryData(CART_KEY, cart)
    },
    onSettled: (_cart, error) => {
      if (othersInFlight()) return
      // After a failure the restored cart may be stale (stock changed, say).
      if (error || skippedResponseRef.current)
        void queryClient.invalidateQueries({ queryKey: CART_KEY })
      skippedResponseRef.current = false
    },
  })
}

function withQuantity(cart: Cart, itemId: number, quantity: number): Cart {
  const items = cart.items.map((item) => (item.id === itemId ? { ...item, quantity } : item))
  return { ...cart, items, itemCount: items.reduce((sum, item) => sum + item.quantity, 0) }
}

function without(cart: Cart, itemId: number): Cart {
  const items = cart.items.filter((item) => item.id !== itemId)
  return { ...cart, items, itemCount: items.reduce((sum, item) => sum + item.quantity, 0) }
}

export function useCart() {
  const [error, setError] = useState<string | null>(null)
  const skippedResponseRef = useRef(false)
  const query = useQuery({ queryKey: CART_KEY, queryFn: ({ signal }) => fetchCart(signal) })

  const update = useOptimisticCartWrite(
    ({ itemId, quantity }: { itemId: number; quantity: number }) =>
      updateCartItem(itemId, quantity),
    (cart, { itemId, quantity }) => withQuantity(cart, itemId, quantity),
    setError,
    skippedResponseRef,
  )
  const remove = useOptimisticCartWrite(
    (itemId: number) => removeCartItem(itemId),
    (cart, itemId) => without(cart, itemId),
    setError,
    skippedResponseRef,
  )

  return {
    query,
    cart: query.data,
    error,
    dismissError: () => {
      setError(null)
    },
    isUpdating: update.isPending || remove.isPending,
    setQuantity: (itemId: number, quantity: number) => {
      setError(null)
      update.mutate({ itemId, quantity })
    },
    removeItem: (itemId: number) => {
      setError(null)
      remove.mutate(itemId)
    },
  }
}

/** Adding is not optimistic: the new line's name, price and stock come from the server. */
export function useAddToCart() {
  const queryClient = useQueryClient()
  const mutation = useMutation({
    mutationKey: CART_WRITE,
    mutationFn: ({ variantId, quantity }: { variantId: number; quantity: number }) =>
      addCartItem(variantId, quantity),
    onSuccess: (cart) => {
      queryClient.setQueryData(CART_KEY, cart)
    },
  })

  return {
    add: (variantId: number, quantity = 1) => mutation.mutateAsync({ variantId, quantity }),
    isAdding: mutation.isPending,
    error: mutation.error ? cartErrorMessage(mutation.error) : null,
    reset: mutation.reset,
  }
}
