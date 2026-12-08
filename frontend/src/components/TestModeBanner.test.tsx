import { screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { renderApp } from '../test/render'

afterEach(() => {
  vi.unstubAllEnvs()
})

describe('Test mode banner', () => {
  it('names the test card on every page while payments use a test key', () => {
    renderApp('/no/such/page')

    const banner = screen.getByRole('complementary', { name: 'Test mode' })
    expect(banner).toHaveTextContent('Stripe test mode')
    expect(banner).toHaveTextContent('4242 4242 4242 4242')
  })

  it('is not shown with a live key', () => {
    vi.stubEnv('VITE_STRIPE_PUBLISHABLE_KEY', 'pk_live_fake')
    renderApp('/no/such/page')

    expect(screen.queryByRole('complementary', { name: 'Test mode' })).toBeNull()
  })

  it('is not shown when the shop takes no payments', () => {
    vi.stubEnv('VITE_STRIPE_PUBLISHABLE_KEY', '')
    renderApp('/no/such/page')

    expect(screen.queryByRole('complementary', { name: 'Test mode' })).toBeNull()
  })
})
