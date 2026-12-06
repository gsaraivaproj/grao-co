import { useId } from 'react'
import { Link } from 'react-router'
import type { ProductSummary } from '../api/catalog'
import { formatPrice, roastLabel } from '../lib/format'

export function ProductCard({ product }: { product: ProductSummary }) {
  const titleId = useId()

  return (
    <article
      aria-labelledby={titleId}
      className="group relative flex w-full flex-col rounded-2xl bg-white p-4 shadow-sm ring-1 ring-stone-200 transition hover:shadow-md"
    >
      <img src={product.imageUrl} alt="" className="mx-auto h-48 w-auto" />
      <h2 id={titleId} className="mt-4 text-lg font-semibold text-stone-900">
        {/* The stretched link makes the whole card clickable with a single tab stop. */}
        <Link
          to={`/products/${product.slug}`}
          className="after:absolute after:inset-0 after:rounded-2xl focus-visible:outline-none group-has-[:focus-visible]:ring-2"
        >
          {product.name}
        </Link>
      </h2>
      <p className="text-sm text-stone-600">
        {product.origin} · {roastLabel(product.roast)} roast
      </p>
      <p className="mt-2 text-sm text-stone-700">{product.tastingNotes.join(', ')}</p>
      <p className="mt-auto pt-4 font-medium text-stone-900">
        {product.inStock ? `From ${formatPrice(product.priceFromCents)}` : 'Sold out'}
      </p>
    </article>
  )
}
