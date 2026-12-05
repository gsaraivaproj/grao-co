import { useQuery } from '@tanstack/react-query'
import { fetchCart } from '../api/cart'
import { useCartDrawer } from './CartDrawerContext'
import { CART_KEY } from './useCart'

export const CART_DRAWER_ID = 'cart-drawer'

export function CartButton() {
  const drawer = useCartDrawer()
  const { data } = useQuery({ queryKey: CART_KEY, queryFn: ({ signal }) => fetchCart(signal) })
  const count = data?.itemCount ?? 0

  return (
    <button
      type="button"
      className="btn-secondary gap-2"
      aria-label={`Cart, ${String(count)} ${count === 1 ? 'item' : 'items'}`}
      aria-haspopup="dialog"
      aria-expanded={drawer.isOpen}
      aria-controls={CART_DRAWER_ID}
      onClick={drawer.open}
    >
      Cart
      <span className="rounded-full bg-stone-900 px-2 text-sm text-white">{count}</span>
    </button>
  )
}
