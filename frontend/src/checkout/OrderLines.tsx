import type { OrderItem } from '../api/orders'
import { formatPrice, formatWeight, grindLabel } from '../lib/format'

/** An order's lines and totals, all as the server computed them. */
export function OrderLines({
  items,
  subtotalCents,
  shippingCents,
  totalCents,
}: {
  items: OrderItem[]
  subtotalCents: number
  shippingCents: number
  totalCents: number
}) {
  return (
    <div>
      <ul className="divide-y divide-stone-200">
        {items.map((item) => {
          const details = [grindLabel(item.grind), formatWeight(item.weightGrams)]
          const label = `${item.productName}, ${details.join(', ')}`
          return (
            <li key={item.sku} aria-label={label} className="flex items-center gap-4 py-3">
              <img src={item.imageUrl} alt="" className="h-14 w-auto" />
              <div className="flex-1">
                <p className="font-medium">{item.productName}</p>
                <p className="text-sm text-stone-600">
                  {details.join(' · ')} · {item.quantity} ×{' '}
                  {formatPrice(item.unitPriceCents)}
                </p>
              </div>
              <p className="font-medium">{formatPrice(item.lineTotalCents)}</p>
            </li>
          )
        })}
      </ul>
      <dl className="mt-4 space-y-1 border-t border-stone-200 pt-4">
        <div className="flex justify-between text-stone-700">
          <dt>Subtotal</dt>
          <dd>{formatPrice(subtotalCents)}</dd>
        </div>
        <div className="flex justify-between text-stone-700">
          <dt>Shipping</dt>
          <dd>{formatPrice(shippingCents)}</dd>
        </div>
        <div className="flex justify-between text-lg font-semibold">
          <dt>Total</dt>
          <dd>{formatPrice(totalCents)}</dd>
        </div>
      </dl>
    </div>
  )
}
