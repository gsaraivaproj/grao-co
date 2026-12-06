import { QueryClientProvider } from '@tanstack/react-query'
import { render } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { useEffect, type ReactNode } from 'react'
import { MemoryRouter, useLocation } from 'react-router'
import { App } from '../App'
import { createQueryClient } from '../queryClient'

function LocationSpy({ onChange }: { onChange: (path: string) => void }) {
  const location = useLocation()
  useEffect(() => {
    onChange(`${location.pathname}${location.search}`)
  }, [location, onChange])
  return null
}

/** Renders the whole app at a URL with a fresh query cache, as a user would land on it. */
export function renderApp(path = '/', ui: ReactNode = <App />) {
  let currentLocation = path
  const queryClient = createQueryClient()
  queryClient.setDefaultOptions({
    queries: { ...queryClient.getDefaultOptions().queries, retry: false },
  })

  return {
    user: userEvent.setup(),
    queryClient,
    location: () => currentLocation,
    ...render(
      <QueryClientProvider client={queryClient}>
        <MemoryRouter initialEntries={[path]}>
          {ui}
          <LocationSpy
            onChange={(next) => {
              currentLocation = next
            }}
          />
        </MemoryRouter>
      </QueryClientProvider>,
    ),
  }
}
