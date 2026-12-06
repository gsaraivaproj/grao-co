import { http, HttpResponse, type JsonBodyType } from 'msw'
import type { Cart, CartItem } from '../api/cart'
import type { Product } from '../api/catalog'
import { apiUrl } from './server'

type Failure = { status: number; body: JsonBodyType } | 'network'

/**
 * An in-memory stand-in for the cart API, with the same rules as the real one
 * (prices from the variant, stock limits). It outlives a render, which is how
 * tests simulate a page refresh: the cart is still there on the "server".
 */
export class CartBackend {
  private items: { id: number; variantId: number; quantity: number }[] = []
  private nextId = 1
  private failures: Failure[] = []
  readonly requests: string[] = []

  private gate: Promise<void> | null = null
  private readonly products: Product[]

  constructor(products: Product[]) {
    // A copy, so stock changes in one test never leak into the shared fixtures.
    this.products = structuredClone(products)
  }

  /** Holds every write until the returned function is called, to observe optimistic state. */
  pauseWrites(): () => void {
    let release = () => {}
    this.gate = new Promise((resolve) => {
      release = () => {
        this.gate = null
        resolve()
      }
    })
    return release
  }

  /** Puts a line in the cart as if it had been added earlier. */
  seed(variantId: number, quantity: number): number {
    const id = this.nextId++
    this.items.push({ id, variantId, quantity })
    return id
  }

  /** Makes the next write fail with this response (or a network error). */
  failNextWrite(failure: Failure) {
    this.failures.push(failure)
  }

  setStock(variantId: number, stock: number) {
    const variant = this.variant(variantId)
    variant.stock = stock
    variant.inStock = stock > 0
  }

  handlers() {
    return [
      http.get(apiUrl('/cart'), () => {
        this.requests.push('GET /cart')
        return this.respond()
      }),
      http.post(apiUrl('/cart/items'), async ({ request }) => {
        this.requests.push('POST /cart/items')
        const body = (await request.json()) as { variantId: number; quantity: number }
        return this.write(() => {
          const existing = this.items.find((item) => item.variantId === body.variantId)
          const quantity = (existing?.quantity ?? 0) + body.quantity
          if (quantity > this.variant(body.variantId).stock) return insufficientStock()
          if (existing) existing.quantity = quantity
          else this.seed(body.variantId, quantity)
          return null
        })
      }),
      http.patch(apiUrl('/cart/items/:id'), async ({ request, params }) => {
        this.requests.push(`PATCH /cart/items/${String(params.id)}`)
        const body = (await request.json()) as { quantity: number }
        return this.write(() => {
          const item = this.items.find((candidate) => candidate.id === Number(params.id))
          if (!item) return notFound()
          if (body.quantity > this.variant(item.variantId).stock) return insufficientStock()
          item.quantity = body.quantity
          return null
        })
      }),
      http.delete(apiUrl('/cart/items/:id'), ({ params }) => {
        this.requests.push(`DELETE /cart/items/${String(params.id)}`)
        return this.write(() => {
          const before = this.items.length
          this.items = this.items.filter((item) => item.id !== Number(params.id))
          return this.items.length === before ? notFound() : null
        })
      }),
    ]
  }

  private async write(change: () => Response | null): Promise<Response> {
    if (this.gate) await this.gate
    const failure = this.failures.shift()
    if (failure === 'network') return HttpResponse.error()
    if (failure) return HttpResponse.json(failure.body, { status: failure.status })
    return change() ?? this.respond()
  }

  private respond(): Response {
    return HttpResponse.json({ cart: this.cart() })
  }

  cart(): Cart {
    const items: CartItem[] = this.items.map((item) => {
      const product = this.productOf(item.variantId)
      const variant = this.variant(item.variantId)
      return {
        id: item.id,
        variantId: variant.id,
        sku: variant.sku,
        productName: product.name,
        productSlug: product.slug,
        imageUrl: product.imageUrl,
        grind: variant.grind,
        weightGrams: variant.weightGrams,
        unitPriceCents: variant.priceCents,
        quantity: item.quantity,
        lineTotalCents: variant.priceCents * item.quantity,
        stock: variant.stock,
        available: item.quantity <= variant.stock,
      }
    })
    return {
      items,
      itemCount: items.reduce((sum, item) => sum + item.quantity, 0),
      subtotalCents: items.reduce((sum, item) => sum + item.lineTotalCents, 0),
    }
  }

  private productOf(variantId: number): Product {
    const product = this.products.find((candidate) =>
      candidate.variants.some((variant) => variant.id === variantId),
    )
    if (!product) throw new Error(`Unknown variant ${String(variantId)}`)
    return product
  }

  private variant(variantId: number) {
    const variant = this.productOf(variantId).variants.find(
      (candidate) => candidate.id === variantId,
    )
    if (!variant) throw new Error(`Unknown variant ${String(variantId)}`)
    return variant
  }
}

function insufficientStock() {
  return HttpResponse.json(
    { error: { code: 'insufficient_stock', message: 'Quantity only a few left' } },
    { status: 422 },
  )
}

function notFound() {
  return HttpResponse.json(
    { error: { code: 'not_found', message: 'CartItem not found' } },
    { status: 404 },
  )
}
