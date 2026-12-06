import { screen, within } from '@testing-library/react'
import { http, HttpResponse } from 'msw'
import { describe, expect, it } from 'vitest'
import { axeViolations } from '../test/axe'
import { geishaSummary, huilaSummary, productPage, sumatraSummary } from '../test/fixtures'
import { renderApp } from '../test/render'
import { apiUrl, server } from '../test/server'

function serveProducts(respond: (url: URL) => Response) {
  const requests: URL[] = []
  server.use(
    http.get(apiUrl('/products'), ({ request }) => {
      const url = new URL(request.url)
      requests.push(url)
      return respond(url)
    }),
  )
  return requests
}

describe('Product list', () => {
  it('shows a loading message, then every coffee with its price', async () => {
    serveProducts(() => HttpResponse.json(productPage([huilaSummary, geishaSummary])))

    renderApp('/')

    expect(screen.getByRole('status')).toHaveTextContent('Loading coffees…')
    const huilaCard = await screen.findByRole('article', { name: 'Huila Pitalito' })
    expect(screen.getAllByRole('article')).toHaveLength(2)
    expect(within(huilaCard).getByRole('link', { name: 'Huila Pitalito' })).toHaveAttribute(
      'href',
      '/products/huila-pitalito',
    )
    expect(huilaCard).toHaveTextContent('Colombia · Medium roast')
    expect(huilaCard).toHaveTextContent('From €14.50')
    expect(screen.getByRole('article', { name: 'Boquete Geisha' })).toHaveTextContent('Sold out')
  })

  it('filters by roast through the URL', async () => {
    const requests = serveProducts((url) =>
      HttpResponse.json(
        productPage(
          url.searchParams.get('roast') === 'dark'
            ? [sumatraSummary]
            : [huilaSummary, sumatraSummary],
        ),
      ),
    )
    const { user, location } = renderApp('/')
    await screen.findAllByRole('article')

    await user.click(screen.getByRole('button', { name: 'Dark' }))

    expect(await screen.findByRole('link', { name: 'Sumatra Gayo' })).toBeInTheDocument()
    expect(screen.queryByRole('link', { name: 'Huila Pitalito' })).not.toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Dark' })).toHaveAttribute('aria-pressed', 'true')
    expect(location()).toBe('/?roast=dark')
    expect(requests.at(-1)?.searchParams.get('roast')).toBe('dark')
  })

  it('offers to clear the filter when no coffee matches it', async () => {
    serveProducts((url) =>
      HttpResponse.json(productPage(url.searchParams.has('roast') ? [] : [huilaSummary])),
    )
    const { user } = renderApp('/?roast=light')

    expect(await screen.findByText('No light roast coffees right now.')).toBeInTheDocument()
    await user.click(screen.getByRole('button', { name: 'Show all roasts' }))

    expect(await screen.findByRole('link', { name: 'Huila Pitalito' })).toBeInTheDocument()
  })

  it('pages through the catalog when there is more than one page', async () => {
    serveProducts((url) =>
      url.searchParams.get('page') === '2'
        ? HttpResponse.json(
            productPage([sumatraSummary], { page: 2, totalPages: 2, totalCount: 2 }),
          )
        : HttpResponse.json(productPage([huilaSummary], { page: 1, totalPages: 2, totalCount: 2 })),
    )
    const { user } = renderApp('/')
    await screen.findByRole('link', { name: 'Huila Pitalito' })
    expect(screen.getByRole('button', { name: 'Previous' })).toBeDisabled()

    await user.click(screen.getByRole('button', { name: 'Next' }))

    expect(await screen.findByRole('link', { name: 'Sumatra Gayo' })).toBeInTheDocument()
    expect(screen.getByText('Page 2 of 2')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Next' })).toBeDisabled()
  })

  it('shows no pagination for a single page', async () => {
    serveProducts(() => HttpResponse.json(productPage([huilaSummary])))

    renderApp('/')
    await screen.findByRole('link', { name: 'Huila Pitalito' })

    expect(screen.queryByRole('navigation', { name: 'Pagination' })).not.toBeInTheDocument()
  })

  it('shows an error with a retry that loads the list again', async () => {
    let attempts = 0
    serveProducts(() => {
      attempts += 1
      return attempts === 1
        ? HttpResponse.json({ error: { code: 'boom', message: 'down' } }, { status: 500 })
        : HttpResponse.json(productPage([huilaSummary]))
    })
    const { user } = renderApp('/')

    expect(await screen.findByRole('alert')).toHaveTextContent("We couldn't load the coffees.")
    await user.click(screen.getByRole('button', { name: 'Try again' }))

    expect(await screen.findByRole('link', { name: 'Huila Pitalito' })).toBeInTheDocument()
  })

  it('has no detectable accessibility violations', async () => {
    serveProducts(() => HttpResponse.json(productPage([huilaSummary, geishaSummary])))
    const { container } = renderApp('/')
    await screen.findAllByRole('article')

    expect(await axeViolations(container)).toEqual([])
  })
})
