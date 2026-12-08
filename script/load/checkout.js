// k6 load test: visitors browse the catalog, add a bag to a new cart and check
// out. Run it with script/load/run, which starts the API (production mode)
// against its own database and a local fake Stripe, then calls this script.
//
// Each iteration is a new visitor (new cart). Checkout creates a real order
// and reserves real stock in PostgreSQL; only the PaymentIntent call goes to
// the fake Stripe (see script/load/fake_stripe.ru for why).
import http from 'k6/http'
import { check, fail } from 'k6'

const BASE_URL = __ENV.BASE_URL || 'http://localhost:3055'
const VUS = Number(__ENV.VUS || 20)
const HOLD = __ENV.HOLD || '60s'

export const options = {
  scenarios: {
    shoppers: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '15s', target: VUS },
        { duration: HOLD, target: VUS },
        { duration: '5s', target: 0 },
      ],
      gracefulRampDown: '10s',
    },
  },
  // Thresholds double as per-endpoint lines in the summary.
  thresholds: {
    http_req_failed: ['rate<0.01'],
    'http_req_duration{name:catalog}': ['p(95)<500'],
    'http_req_duration{name:product}': ['p(95)<500'],
    'http_req_duration{name:cart_add}': ['p(95)<500'],
    'http_req_duration{name:checkout}': ['p(95)<1500'],
    checks: ['rate>0.99'],
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
}

const JSON_HEADERS = { 'Content-Type': 'application/json', Accept: 'application/json' }

const CONTACT = JSON.stringify({
  email: 'load@example.com',
  shipping: {
    name: 'Load Test',
    line1: 'Rua das Flores 12',
    city: 'Porto',
    postalCode: '4050-262',
    country: 'PT',
  },
})

export default function () {
  // The cart cookie is Secure (the server runs in production mode), and k6's
  // cookie jar will not send a Secure cookie over plain http to localhost, so
  // the visitor's cookie is carried by hand.
  let cart = null
  const withCart = (name) => ({
    headers: JSON_HEADERS,
    tags: { name },
    cookies: cart ? { grao_cart: { value: cart, replace: true } } : {},
  })

  const list = http.get(`${BASE_URL}/api/products?page=${1 + (__ITER % 2)}&per_page=6`, withCart('catalog'))
  check(list, { 'catalog 200': (r) => r.status === 200 })
  const products = list.json('products') || []
  if (products.length === 0) fail('the catalog came back empty')

  const slug = products[__ITER % products.length].slug
  const product = http.get(`${BASE_URL}/api/products/${slug}`, withCart('product'))
  check(product, { 'product 200': (r) => r.status === 200 })
  const variants = product.json('product.variants') || []
  const variant = variants[(__VU + __ITER) % variants.length]

  const added = http.post(
    `${BASE_URL}/api/cart/items`,
    JSON.stringify({ variantId: variant.id, quantity: 1 }),
    withCart('cart_add'),
  )
  check(added, { 'cart add 200': (r) => r.status === 200 })
  const cookie = added.cookies.grao_cart
  if (!cookie || cookie.length === 0) fail('no cart cookie after adding to the cart')
  cart = cookie[0].value

  const checkout = http.post(`${BASE_URL}/api/checkout`, CONTACT, withCart('checkout'))
  check(checkout, {
    'checkout 201': (r) => r.status === 201,
    'checkout returns a client secret': (r) => r.status === 201 && !!r.json('payment.clientSecret'),
  })
}
