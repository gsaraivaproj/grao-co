import { screen, waitFor, within } from '@testing-library/react'
import { http, HttpResponse } from 'msw'
import { describe, expect, it } from 'vitest'
import { axeViolations } from '../test/axe'
import { CartBackend } from '../test/cartBackend'
import { huila } from '../test/fixtures'
import { renderApp } from '../test/render'
import { apiUrl, server } from '../test/server'

const LINE = 'Huila Pitalito, Whole bean, 250 g'

function setup() {
  const backend = new CartBackend([huila])
  server.use(
    ...backend.handlers(),
    http.get(apiUrl('/products/huila-pitalito'), () => HttpResponse.json({ product: huila })),
    http.get(apiUrl('/products'), () =>
      HttpResponse.json({
        products: [],
        meta: { page: 1, perPage: 12, totalCount: 0, totalPages: 0 },
      }),
    ),
  )
  const variant = (index: number) => {
    const found = huila.variants[index]
    if (!found) throw new Error('fixture variant missing')
    return found
  }
  return { backend, variant }
}

async function openCart(user: ReturnType<typeof renderApp>['user'], count: number) {
  await user.click(
    await screen.findByRole('button', {
      name: `Cart, ${String(count)} ${count === 1 ? 'item' : 'items'}`,
    }),
  )
  return screen.getByRole('dialog', { name: 'Your cart' })
}

describe('Cart drawer', () => {
  it('opens from the header with the lines and the subtotal from the server', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 2)
    const { user } = renderApp('/')

    const drawer = await openCart(user, 2)

    const line = within(drawer).getByRole('listitem', { name: LINE })
    expect(within(line).getByRole('status', { name: `Quantity of ${LINE}` })).toHaveTextContent('2')
    expect(line).toHaveTextContent('€29.00')
    expect(within(drawer).getByText('Subtotal').nextSibling).toHaveTextContent('€29.00')
  })

  it('changes quantities and removes lines', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 1)
    const { user } = renderApp('/')
    const drawer = await openCart(user, 1)

    await user.click(within(drawer).getByRole('button', { name: `Increase quantity of ${LINE}` }))
    await waitFor(() => {
      expect(within(drawer).getByText('Subtotal').nextSibling).toHaveTextContent('€29.00')
    })
    expect(screen.getByRole('button', { name: 'Cart, 2 items' })).toBeInTheDocument()

    await user.click(within(drawer).getByRole('button', { name: `Remove ${LINE}` }))

    expect(await within(drawer).findByText('Your cart is empty.')).toBeInTheDocument()
    expect(backend.cart().items).toHaveLength(0)
  })

  it('rolls a quantity back and says so when the server refuses it', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 1)
    const { user } = renderApp('/')
    const drawer = await openCart(user, 1)
    backend.failNextWrite({ status: 500, body: { error: { code: 'boom', message: 'down' } } })

    await user.click(within(drawer).getByRole('button', { name: `Increase quantity of ${LINE}` }))

    expect(await within(drawer).findByRole('alert')).toHaveTextContent(
      "We couldn't update your cart. Please try again.",
    )
    expect(within(drawer).getByRole('status', { name: `Quantity of ${LINE}` })).toHaveTextContent(
      '1',
    )
    expect(within(drawer).getByText('Subtotal').nextSibling).toHaveTextContent('€14.50')
  })

  it('survives a page refresh because the cart lives on the server', async () => {
    const { backend } = setup()
    const first = renderApp('/products/huila-pitalito')
    await first.user.click(await screen.findByRole('button', { name: 'Add to cart' }))
    expect(await screen.findByRole('dialog', { name: 'Your cart' })).toBeInTheDocument()
    first.unmount()

    const second = renderApp('/') // a fresh app and an empty query cache, like a reload

    const drawer = await openCart(second.user, 1)
    expect(within(drawer).getByRole('listitem', { name: LINE })).toBeInTheDocument()
    expect(
      backend.requests.filter((request) => request === 'GET /cart').length,
    ).toBeGreaterThanOrEqual(2)
  })

  it('warns about a line that ran out of stock and stops increases at the stock', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 3)
    backend.setStock(variant(0).id, 2)
    const { user } = renderApp('/')

    const drawer = await openCart(user, 3)

    expect(within(drawer).getByText('Only 2 left: lower the quantity.')).toBeInTheDocument()
    expect(
      within(drawer).getByRole('button', { name: `Increase quantity of ${LINE}` }),
    ).toBeDisabled()
  })

  it('shows an error under the button when adding more than the stock', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(1).id, 3) // filter 250 g has 3 in stock
    const { user } = renderApp('/products/huila-pitalito')
    await user.click(await screen.findByRole('radio', { name: 'Filter' }))

    await user.click(screen.getByRole('button', { name: 'Add to cart' }))

    expect(await screen.findByRole('alert')).toHaveTextContent("We don't have that many bags left.")
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  })

  it('leads to checkout', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 3)
    const { user, location } = renderApp('/')
    const drawer = await openCart(user, 3)

    await user.click(within(drawer).getByRole('link', { name: 'Checkout' }))

    expect(location()).toBe('/checkout')
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  })

  it('offers no checkout while a line has run out, and says what to fix', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 3)
    backend.setStock(variant(0).id, 2)
    const { user } = renderApp('/')

    const drawer = await openCart(user, 3)

    expect(within(drawer).queryByRole('link', { name: 'Checkout' })).toBeNull()
    expect(within(drawer).getByText('Fix the lines marked above to check out.')).toBeInTheDocument()
  })

  it('closes with Escape and gives focus back to the cart button', async () => {
    setup()
    const { user } = renderApp('/')
    const drawer = await openCart(user, 0)
    expect(within(drawer).getByRole('button', { name: 'Close' })).toHaveFocus()

    await user.keyboard('{Escape}')

    expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Cart, 0 items' })).toHaveFocus()
  })

  it('has no detectable accessibility violations when open', async () => {
    const { backend, variant } = setup()
    backend.seed(variant(0).id, 1)
    const { user, container } = renderApp('/')
    await openCart(user, 1)

    expect(await axeViolations(container)).toEqual([])
  })
})
