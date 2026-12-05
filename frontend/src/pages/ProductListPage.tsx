import { keepPreviousData, useQuery } from '@tanstack/react-query'
import { useSearchParams } from 'react-router'
import { fetchProducts, ROASTS, type Roast } from '../api/catalog'
import { Pagination } from '../components/Pagination'
import { ProductCard } from '../components/ProductCard'
import { RoastFilter } from '../components/RoastFilter'
import { EmptyState, LoadError, Loading } from '../components/StatusMessages'
import { roastLabel } from '../lib/format'

function parseRoast(value: string | null): Roast | undefined {
  return ROASTS.find((roast) => roast === value)
}

function parsePage(value: string | null): number {
  const page = Number(value)
  return Number.isInteger(page) && page > 0 ? page : 1
}

export function ProductListPage() {
  // Filters live in the URL, so a filtered list can be shared, bookmarked and refreshed.
  const [searchParams, setSearchParams] = useSearchParams()
  const roast = parseRoast(searchParams.get('roast'))
  const page = parsePage(searchParams.get('page'))

  const query = useQuery({
    queryKey: ['products', { roast, page }],
    queryFn: ({ signal }) => fetchProducts({ roast, page }, signal),
    placeholderData: keepPreviousData,
  })

  const update = (next: { roast?: Roast | undefined; page?: number }) => {
    const params = new URLSearchParams()
    const nextRoast = 'roast' in next ? next.roast : roast
    if (nextRoast) params.set('roast', nextRoast)
    if (next.page && next.page > 1) params.set('page', String(next.page))
    setSearchParams(params)
  }

  return (
    <>
      <div className="mb-8 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <h1 className="text-3xl font-semibold tracking-tight">Our coffees</h1>
          <p className="mt-1 text-stone-700">
            Single origins, each available whole or ground for your brewer.
          </p>
        </div>
        <RoastFilter
          value={roast}
          onChange={(nextRoast) => {
            update({ roast: nextRoast })
          }}
        />
      </div>

      {query.isPending && <Loading label="Loading coffees…" />}

      {query.isError && (
        <LoadError
          message="We couldn't load the coffees."
          onRetry={() => {
            void query.refetch()
          }}
        />
      )}

      {query.isSuccess && query.data.products.length === 0 && (
        <EmptyState>
          <p>No {roast ? `${roastLabel(roast).toLowerCase()} roast ` : ''}coffees right now.</p>
          {roast && (
            <button
              type="button"
              className="btn-secondary mt-4"
              onClick={() => {
                update({ roast: undefined })
              }}
            >
              Show all roasts
            </button>
          )}
        </EmptyState>
      )}

      {query.isSuccess && query.data.products.length > 0 && (
        <>
          <ul className="grid gap-6 sm:grid-cols-2 lg:grid-cols-3" aria-busy={query.isFetching}>
            {query.data.products.map((product) => (
              <li key={product.id} className="flex">
                <ProductCard product={product} />
              </li>
            ))}
          </ul>
          <Pagination
            page={query.data.meta.page}
            totalPages={query.data.meta.totalPages}
            onChange={(nextPage) => {
              update({ page: nextPage })
            }}
          />
        </>
      )}
    </>
  )
}
