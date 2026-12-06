import { screen } from '@testing-library/react'
import { http, HttpResponse } from 'msw'
import { describe, expect, it, vi } from 'vitest'
import { axeViolations } from '../test/axe'
import { huila } from '../test/fixtures'
import { renderApp } from '../test/render'
import { apiUrl, server } from '../test/server'

function serveHuila() {
  server.use(
    http.get(apiUrl('/products/huila-pitalito'), () => HttpResponse.json({ product: huila })),
  )
}

describe('Product page', () => {
  it('shows the coffee and starts on the first variant in stock', async () => {
    serveHuila()

    renderApp('/products/huila-pitalito')

    expect(screen.getByRole('status')).toHaveTextContent('Loading coffee…')
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Huila Pitalito' }),
    ).toBeInTheDocument()
    expect(screen.getByText(huila.description)).toBeInTheDocument()
    expect(screen.getByRole('radio', { name: 'Whole bean' })).toBeChecked()
    expect(screen.getByRole('radio', { name: '250 g' })).toBeChecked()
    expect(screen.getByTestId('variant-price')).toHaveTextContent('€14.50')
    expect(screen.getByText('In stock')).toBeInTheDocument()
  })

  it('updates price and stock as the grind and the bag size change', async () => {
    serveHuila()
    const { user } = renderApp('/products/huila-pitalito')
    await screen.findByRole('heading', { level: 1 })

    await user.click(screen.getByRole('radio', { name: 'Filter' }))
    expect(screen.getByText('Only 3 left')).toBeInTheDocument()

    await user.click(screen.getByRole('radio', { name: '1 kg' }))
    expect(screen.getByTestId('variant-price')).toHaveTextContent('€49.00')
    expect(screen.getByText('In stock')).toBeInTheDocument()
  })

  it('marks a sold-out combination', async () => {
    serveHuila()
    const { user } = renderApp('/products/huila-pitalito')
    await screen.findByRole('heading', { level: 1 })

    await user.click(screen.getByRole('radio', { name: 'Espresso' }))

    expect(screen.getByRole('radio', { name: '1 kg (sold out)' })).toBeInTheDocument()
    await user.click(screen.getByRole('radio', { name: '1 kg (sold out)' }))
    expect(screen.getAllByText('Sold out')).toHaveLength(2) // stock line and the disabled button
    expect(screen.getByRole('button', { name: 'Sold out' })).toBeDisabled()
  })

  it('says the coffee does not exist when the API answers 404', async () => {
    server.use(
      http.get(apiUrl('/products/nope'), () =>
        HttpResponse.json(
          { error: { code: 'not_found', message: 'Product not found' } },
          { status: 404 },
        ),
      ),
    )

    renderApp('/products/nope')

    expect(await screen.findByText("We couldn't find that coffee.")).toBeInTheDocument()
    expect(screen.getByRole('link', { name: 'Browse coffees' })).toHaveAttribute('href', '/')
  })

  it('shows an error with a retry when the API fails', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined)
    let attempts = 0
    server.use(
      http.get(apiUrl('/products/huila-pitalito'), () => {
        attempts += 1
        return attempts === 1 ? HttpResponse.error() : HttpResponse.json({ product: huila })
      }),
    )
    const { user } = renderApp('/products/huila-pitalito')

    expect(await screen.findByRole('alert')).toHaveTextContent("We couldn't load this coffee.")
    await user.click(screen.getByRole('button', { name: 'Try again' }))

    expect(
      await screen.findByRole('heading', { level: 1, name: 'Huila Pitalito' }),
    ).toBeInTheDocument()
  })

  it('has no detectable accessibility violations', async () => {
    serveHuila()
    const { container } = renderApp('/products/huila-pitalito')
    await screen.findByRole('heading', { level: 1 })

    expect(await axeViolations(container)).toEqual([])
  })
})
