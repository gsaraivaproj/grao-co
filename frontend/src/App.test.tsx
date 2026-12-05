import { render, screen } from '@testing-library/react'
import { http, HttpResponse } from 'msw'
import { describe, expect, it, vi } from 'vitest'
import { App } from './App'
import { apiUrl, server } from './test/server'

describe('App', () => {
  it('shows that the API is up once the health check answers', async () => {
    server.use(http.get(apiUrl('/health'), () => HttpResponse.json({ status: 'ok', database: 'ok' })))

    render(<App />)

    expect(screen.getByRole('status')).toHaveTextContent('Checking the API…')
    expect(await screen.findByText('API and database are up.')).toBeInTheDocument()
  })

  it('says the API is unreachable when the health check fails', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined)
    server.use(
      http.get(apiUrl('/health'), () =>
        HttpResponse.json({ status: 'error', database: 'unreachable' }, { status: 503 }),
      ),
    )

    render(<App />)

    expect(await screen.findByText('The API is not reachable right now.')).toBeInTheDocument()
  })
})
