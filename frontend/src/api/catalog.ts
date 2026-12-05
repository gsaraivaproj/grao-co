import { apiGet } from './client'

export type Roast = 'light' | 'medium' | 'dark'
export type Grind = 'whole_bean' | 'filter' | 'espresso'

export const ROASTS: readonly Roast[] = ['light', 'medium', 'dark']
export const GRINDS: readonly Grind[] = ['whole_bean', 'filter', 'espresso']

export interface ProductSummary {
  id: number
  slug: string
  name: string
  origin: string
  roast: Roast
  tastingNotes: string[]
  imageUrl: string
  priceFromCents: number
  inStock: boolean
}

export interface Variant {
  id: number
  sku: string
  grind: Grind
  weightGrams: number
  priceCents: number
  stock: number
  inStock: boolean
}

export interface Product extends Omit<ProductSummary, 'priceFromCents' | 'inStock'> {
  description: string
  variants: Variant[]
}

export interface ProductPage {
  products: ProductSummary[]
  meta: { page: number; perPage: number; totalCount: number; totalPages: number }
}

export interface ProductFilters {
  roast?: Roast | undefined
  page?: number | undefined
}

export function fetchProducts(filters: ProductFilters, signal?: AbortSignal): Promise<ProductPage> {
  const params = new URLSearchParams()
  if (filters.roast) params.set('roast', filters.roast)
  if (filters.page && filters.page > 1) params.set('page', String(filters.page))
  const query = params.toString()
  return apiGet<ProductPage>(`/products${query ? `?${query}` : ''}`, signal)
}

export async function fetchProduct(slug: string, signal?: AbortSignal): Promise<Product> {
  const body = await apiGet<{ product: Product }>(`/products/${encodeURIComponent(slug)}`, signal)
  return body.product
}
