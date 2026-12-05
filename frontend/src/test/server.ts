import { http, HttpResponse } from 'msw'
import { setupServer } from 'msw/node'

export const apiUrl = (path: string) => `http://api.test${path}`

// The header shows the cart on every page, so an empty cart is the default.
// Everything else is registered by each test with server.use(...), so a test
// states the API responses it depends on; any other request fails it.
export const server = setupServer(
  http.get(apiUrl('/cart'), () =>
    HttpResponse.json({ cart: { items: [], itemCount: 0, subtotalCents: 0 } }),
  ),
)
