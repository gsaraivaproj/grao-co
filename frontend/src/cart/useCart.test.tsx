import { QueryClientProvider } from '@tanstack/react-query'
import { act, renderHook, waitFor } from '@testing-library/react'
import type { ReactNode } from 'react'
import { describe, expect, it } from 'vitest'
import { createQueryClient } from '../queryClient'
import { CartBackend } from '../test/cartBackend'
import { huila } from '../test/fixtures'
import { server } from '../test/server'
import { useCart } from './useCart'

const [wholeBean250, filter250] = huila.variants

function setup() {
  if (!wholeBean250 || !filter250) throw new Error('fixture variants missing')
  const backend = new CartBackend([huila])
  server.use(...backend.handlers())
  const queryClient = createQueryClient()
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
  )
  return { backend, wholeBean250, filter250, wrapper }
}

describe('useCart', () => {
  it('loads the cart from the server', async () => {
    const { backend, wholeBean250, wrapper } = setup()
    backend.seed(wholeBean250.id, 2)

    const { result } = renderHook(() => useCart(), { wrapper })

    await waitFor(() => {
      expect(result.current.cart?.itemCount).toBe(2)
    })
    expect(result.current.cart?.subtotalCents).toBe(2900)
  })

  it('shows a new quantity at once and takes the subtotal from the server', async () => {
    const { backend, wholeBean250, wrapper } = setup()
    const itemId = backend.seed(wholeBean250.id, 1)
    const { result } = renderHook(() => useCart(), { wrapper })
    await waitFor(() => {
      expect(result.current.cart).toBeDefined()
    })
    const release = backend.pauseWrites()

    act(() => {
      result.current.setQuantity(itemId, 3)
    })

    await waitFor(() => {
      expect(result.current.cart?.items[0]?.quantity).toBe(3)
    })
    expect(result.current.isUpdating).toBe(true)
    expect(result.current.cart?.subtotalCents).toBe(1450) // not computed in the browser

    release()
    await waitFor(() => {
      expect(result.current.cart?.subtotalCents).toBe(4350)
    })
    expect(result.current.isUpdating).toBe(false)
  })

  it('puts the previous quantity back and explains why when the server refuses', async () => {
    const { backend, filter250, wrapper } = setup()
    const itemId = backend.seed(filter250.id, 2)
    const { result } = renderHook(() => useCart(), { wrapper })
    await waitFor(() => {
      expect(result.current.cart).toBeDefined()
    })
    backend.failNextWrite({
      status: 422,
      body: { error: { code: 'insufficient_stock', message: 'Quantity only 3 left' } },
    })

    act(() => {
      result.current.setQuantity(itemId, 4)
    })

    await waitFor(() => {
      expect(result.current.error).toBe("We don't have that many bags left.")
    })
    expect(result.current.cart?.items[0]?.quantity).toBe(2)
  })

  it('passes on how long to wait when the server limits the requests', async () => {
    const { backend, filter250, wrapper } = setup()
    const itemId = backend.seed(filter250.id, 2)
    const { result } = renderHook(() => useCart(), { wrapper })
    await waitFor(() => {
      expect(result.current.cart).toBeDefined()
    })
    backend.failNextWrite({
      status: 429,
      body: {
        error: { code: 'rate_limited', message: 'Too many requests. Please wait 20 seconds and try again.' },
      },
    })

    act(() => {
      result.current.setQuantity(itemId, 3)
    })

    await waitFor(() => {
      expect(result.current.error).toBe('Too many requests. Please wait 20 seconds and try again.')
    })
    expect(result.current.cart?.items[0]?.quantity).toBe(2)
  })

  it('removes a line at once and restores it if the request fails', async () => {
    const { backend, wholeBean250, wrapper } = setup()
    const itemId = backend.seed(wholeBean250.id, 1)
    const { result } = renderHook(() => useCart(), { wrapper })
    await waitFor(() => {
      expect(result.current.cart).toBeDefined()
    })
    const release = backend.pauseWrites()
    backend.failNextWrite('network')

    act(() => {
      result.current.removeItem(itemId)
    })
    await waitFor(() => {
      expect(result.current.cart?.items).toHaveLength(0)
    })

    release()
    await waitFor(() => {
      expect(result.current.cart?.items).toHaveLength(1)
    })
    expect(result.current.error).toBe("We couldn't update your cart. Please try again.")
  })
})
