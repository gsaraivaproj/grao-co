import { useQuery } from '@tanstack/react-query'
import { useState } from 'react'
import { Link, useParams } from 'react-router'
import { fetchProduct, type Product } from '../api/catalog'
import { isNotFound } from '../api/client'
import { LoadError, Loading } from '../components/StatusMessages'
import { VariantPicker } from '../components/VariantPicker'
import { roastLabel } from '../lib/format'
import { initialChoice, type VariantChoice } from '../lib/variants'
import { NotFoundPage } from './NotFoundPage'

export function ProductPage() {
  const { slug = '' } = useParams()
  const query = useQuery({
    queryKey: ['product', slug],
    queryFn: ({ signal }) => fetchProduct(slug, signal),
  })

  if (query.isPending) return <Loading label="Loading coffee…" />
  if (query.isError) {
    if (isNotFound(query.error)) return <NotFoundPage message="We couldn't find that coffee." />
    return (
      <LoadError
        message="We couldn't load this coffee."
        onRetry={() => {
          void query.refetch()
        }}
      />
    )
  }
  return <ProductDetails key={query.data.id} product={query.data} />
}

function ProductDetails({ product }: { product: Product }) {
  const [choice, setChoice] = useState<VariantChoice | undefined>(() =>
    initialChoice(product.variants),
  )

  return (
    <article className="grid gap-10 md:grid-cols-2">
      <div className="flex items-start justify-center rounded-3xl bg-white p-8 ring-1 ring-stone-200">
        <img src={product.imageUrl} alt="" className="h-80 w-auto" />
      </div>
      <div>
        <Link to="/" className="text-sm text-stone-600 underline-offset-4 hover:underline">
          ← All coffees
        </Link>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight">{product.name}</h1>
        <p className="mt-1 text-stone-600">
          {product.origin} · {roastLabel(product.roast)} roast
        </p>
        <p className="mt-4 font-medium text-stone-800">{product.tastingNotes.join(' · ')}</p>
        <p className="mt-4 leading-relaxed text-stone-700">{product.description}</p>

        <div className="mt-8">
          {choice ? (
            <VariantPicker variants={product.variants} choice={choice} onChange={setChoice} />
          ) : (
            <p className="text-stone-700">This coffee is not available right now.</p>
          )}
        </div>
      </div>
    </article>
  )
}
