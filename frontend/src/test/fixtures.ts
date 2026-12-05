import type { Product, ProductPage, ProductSummary, Variant } from '../api/catalog'
import type { Order } from '../api/orders'

export const huilaSummary: ProductSummary = {
  id: 1,
  slug: 'huila-pitalito',
  name: 'Huila Pitalito',
  origin: 'Colombia',
  roast: 'medium',
  tastingNotes: ['red apple', 'panela', 'milk chocolate'],
  imageUrl: '/artwork/huila-pitalito.svg',
  priceFromCents: 1450,
  inStock: true,
}

export const sumatraSummary: ProductSummary = {
  id: 2,
  slug: 'sumatra-gayo',
  name: 'Sumatra Gayo',
  origin: 'Indonesia',
  roast: 'dark',
  tastingNotes: ['cedar', 'dark chocolate', 'molasses'],
  imageUrl: '/artwork/sumatra-gayo.svg',
  priceFromCents: 1400,
  inStock: true,
}

export const geishaSummary: ProductSummary = {
  id: 3,
  slug: 'boquete-geisha',
  name: 'Boquete Geisha',
  origin: 'Panama',
  roast: 'light',
  tastingNotes: ['jasmine', 'white peach', 'honeysuckle'],
  imageUrl: '/artwork/boquete-geisha.svg',
  priceFromCents: 3200,
  inStock: false,
}

export function productPage(
  products: ProductSummary[],
  meta: Partial<ProductPage['meta']> = {},
): ProductPage {
  return {
    products,
    meta: { page: 1, perPage: 12, totalCount: products.length, totalPages: 1, ...meta },
  }
}

let nextVariantId = 100

function variant(
  grind: Variant['grind'],
  weightGrams: number,
  priceCents: number,
  stock: number,
): Variant {
  nextVariantId += 1
  return {
    id: nextVariantId,
    sku: `HUI-${grind}-${String(weightGrams)}`,
    grind,
    weightGrams,
    priceCents,
    stock,
    inStock: stock > 0,
  }
}

export const huila: Product = {
  id: 1,
  slug: 'huila-pitalito',
  name: 'Huila Pitalito',
  origin: 'Colombia',
  roast: 'medium',
  tastingNotes: ['red apple', 'panela', 'milk chocolate'],
  description:
    'Caturra and Castillo from family farms around Pitalito, in southern Huila. Washed and patio dried.',
  imageUrl: '/artwork/huila-pitalito.svg',
  variants: [
    variant('whole_bean', 250, 1450, 40),
    variant('filter', 250, 1450, 3),
    variant('espresso', 250, 1450, 40),
    variant('whole_bean', 1000, 4900, 12),
    variant('filter', 1000, 4900, 12),
    variant('espresso', 1000, 4900, 0),
  ],
}

/** An order as GET /api/orders/:token returns it, waiting for the webhook. */
export function orderFixture(overrides: Partial<Order> = {}): Order {
  return {
    token: 'tok_4mZp9QeVxB2nH7sKcW1yR8tJdL5fG3aU',
    status: 'awaiting_payment',
    email: 'ana@example.com',
    shipping: {
      name: 'Ana Ribeiro',
      line1: 'Rua das Flores 12',
      line2: '3.º esq.',
      city: 'Porto',
      postalCode: '4050-262',
      country: 'PT',
    },
    items: [
      {
        productName: 'Huila Pitalito',
        productSlug: 'huila-pitalito',
        imageUrl: '/artwork/huila-pitalito.svg',
        sku: 'HUI-whole_bean-250',
        grind: 'whole_bean',
        weightGrams: 250,
        unitPriceCents: 1450,
        quantity: 2,
        lineTotalCents: 2900,
      },
    ],
    subtotalCents: 2900,
    shippingCents: 490,
    totalCents: 3390,
    currency: 'eur',
    payment: null,
    failureMessage: null,
    reservedUntil: '2026-12-06T14:32:00Z',
    placedAt: '2026-12-06T14:17:00Z',
    paidAt: null,
    ...overrides,
  }
}
