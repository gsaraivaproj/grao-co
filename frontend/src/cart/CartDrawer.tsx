import { useEffect, useRef } from 'react'
import { Link } from 'react-router'
import type { CartItem } from '../api/cart'
import { LoadError, Loading } from '../components/StatusMessages'
import { formatPrice, formatWeight, grindLabel } from '../lib/format'
import { CART_DRAWER_ID } from './CartButton'
import { useCartDrawer } from './CartDrawerContext'
import { useCart } from './useCart'

export function CartDrawer() {
  const drawer = useCartDrawer()
  if (!drawer.isOpen) return null
  return <OpenDrawer onClose={drawer.close} />
}

function OpenDrawer({ onClose }: { onClose: () => void }) {
  const cart = useCart()
  const panel = useRef<HTMLDivElement>(null)
  const closeButton = useRef<HTMLButtonElement>(null)

  // Focus moves into the drawer on open and back to whatever opened it on close.
  useEffect(() => {
    const opener = document.activeElement instanceof HTMLElement ? document.activeElement : null
    closeButton.current?.focus()
    return () => opener?.focus()
  }, [])

  const onKeyDown = (event: React.KeyboardEvent) => {
    if (event.key === 'Escape') {
      onClose()
      return
    }
    if (event.key !== 'Tab' || !panel.current) return
    // Keep Tab inside the modal drawer.
    const focusable = panel.current.querySelectorAll<HTMLElement>(
      'a[href], button:not([disabled]), input:not([disabled])',
    )
    const first = focusable[0]
    const last = focusable[focusable.length - 1]
    if (event.shiftKey && document.activeElement === first) {
      event.preventDefault()
      last?.focus()
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault()
      first?.focus()
    }
  }

  return (
    <div className="fixed inset-0 z-40" onKeyDown={onKeyDown}>
      <div className="absolute inset-0 bg-stone-900/40" aria-hidden="true" onClick={onClose} />
      <div
        ref={panel}
        id={CART_DRAWER_ID}
        role="dialog"
        aria-modal="true"
        aria-labelledby="cart-drawer-title"
        className="absolute inset-y-0 right-0 flex w-full max-w-md flex-col bg-white shadow-xl"
      >
        <div className="flex items-center justify-between border-b border-stone-200 px-6 py-4">
          <h2 id="cart-drawer-title" className="text-xl font-semibold">
            Your cart
          </h2>
          <button ref={closeButton} type="button" className="btn-secondary" onClick={onClose}>
            Close
          </button>
        </div>

        <div className="flex-1 overflow-y-auto px-6 py-4">
          {cart.error && (
            <div
              role="alert"
              className="mb-4 flex items-start justify-between gap-3 rounded-lg bg-red-50 p-3 text-red-800"
            >
              <span>{cart.error}</span>
              <button type="button" className="text-sm underline" onClick={cart.dismissError}>
                Dismiss
              </button>
            </div>
          )}

          {cart.query.isPending && <Loading label="Loading your cart…" />}
          {cart.query.isError && (
            <LoadError
              message="We couldn't load your cart."
              onRetry={() => {
                void cart.query.refetch()
              }}
            />
          )}
          {cart.cart?.items.length === 0 && (
            <div className="py-16 text-center">
              <p className="text-stone-700">Your cart is empty.</p>
              <Link to="/" className="btn-primary mt-4" onClick={onClose}>
                Browse coffees
              </Link>
            </div>
          )}
          {cart.cart && cart.cart.items.length > 0 && (
            <ul className="divide-y divide-stone-200">
              {cart.cart.items.map((item) => (
                <CartLine
                  key={item.id}
                  item={item}
                  isUpdating={cart.isUpdating}
                  onNavigate={onClose}
                  onQuantity={(quantity) => {
                    cart.setQuantity(item.id, quantity)
                  }}
                  onRemove={() => {
                    cart.removeItem(item.id)
                  }}
                />
              ))}
            </ul>
          )}
        </div>

        {cart.cart && cart.cart.items.length > 0 && (
          <div className="border-t border-stone-200 px-6 py-4">
            <div
              className="flex items-baseline justify-between"
              aria-live="polite"
              aria-busy={cart.isUpdating}
            >
              <span className="text-stone-700">Subtotal</span>
              <span className={`text-xl font-semibold ${cart.isUpdating ? 'text-stone-400' : ''}`}>
                {cart.isUpdating ? 'Updating…' : formatPrice(cart.cart.subtotalCents)}
              </span>
            </div>
            <p className="mt-1 text-sm text-stone-600">Shipping is calculated at checkout.</p>
            {cart.cart.items.every((item) => item.available) ? (
              <Link to="/checkout" className="btn-primary mt-4 w-full" onClick={onClose}>
                Checkout
              </Link>
            ) : (
              <p className="mt-4 text-sm font-medium text-red-700">
                Fix the lines marked above to check out.
              </p>
            )}
          </div>
        )}
      </div>
    </div>
  )
}

function CartLine({
  item,
  isUpdating,
  onQuantity,
  onRemove,
  onNavigate,
}: {
  item: CartItem
  isUpdating: boolean
  onQuantity: (quantity: number) => void
  onRemove: () => void
  onNavigate: () => void
}) {
  const label = `${item.productName}, ${grindLabel(item.grind)}, ${formatWeight(item.weightGrams)}`

  return (
    <li className="flex gap-4 py-4" aria-label={label}>
      <img src={item.imageUrl} alt="" className="h-20 w-auto" />
      <div className="flex flex-1 flex-col gap-1">
        <Link
          to={`/products/${item.productSlug}`}
          className="font-medium hover:underline"
          onClick={onNavigate}
        >
          {item.productName}
        </Link>
        <p className="text-sm text-stone-600">
          {grindLabel(item.grind)} · {formatWeight(item.weightGrams)} ·{' '}
          {formatPrice(item.unitPriceCents)}
        </p>
        {!item.available && (
          <p className="text-sm font-medium text-red-700">
            {item.stock === 0
              ? 'Sold out: please remove it.'
              : `Only ${String(item.stock)} left: lower the quantity.`}
          </p>
        )}
        <div className="mt-1 flex items-center gap-3">
          <div className="flex items-center rounded-full border border-stone-300">
            <button
              type="button"
              className="px-3 py-1 disabled:opacity-40"
              aria-label={`Decrease quantity of ${label}`}
              disabled={item.quantity <= 1}
              onClick={() => {
                onQuantity(item.quantity - 1)
              }}
            >
              −
            </button>
            <output className="min-w-8 text-center" aria-label={`Quantity of ${label}`}>
              {item.quantity}
            </output>
            <button
              type="button"
              className="px-3 py-1 disabled:opacity-40"
              aria-label={`Increase quantity of ${label}`}
              disabled={item.quantity >= item.stock}
              onClick={() => {
                onQuantity(item.quantity + 1)
              }}
            >
              +
            </button>
          </div>
          <button
            type="button"
            className="text-sm text-stone-600 underline"
            aria-label={`Remove ${label}`}
            onClick={onRemove}
          >
            Remove
          </button>
        </div>
      </div>
      {/* Money comes from the server, so it fades until the server confirms a change. */}
      <p className={`font-medium ${isUpdating ? 'text-stone-400' : ''}`}>
        {formatPrice(item.lineTotalCents)}
      </p>
    </li>
  )
}
