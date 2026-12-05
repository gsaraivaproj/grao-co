import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it, vi } from 'vitest'
import { ErrorBoundary } from './ErrorBoundary'

let shouldThrow = true

function Fragile() {
  if (shouldThrow) throw new Error('render failed')
  return <p>Recovered</p>
}

describe('ErrorBoundary', () => {
  it('replaces a crashed tree with a message, and retries on request', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined)
    shouldThrow = true
    render(
      <ErrorBoundary>
        <Fragile />
      </ErrorBoundary>,
    )

    expect(screen.getByRole('alert')).toHaveTextContent('Something went wrong')

    shouldThrow = false
    await userEvent.click(screen.getByRole('button', { name: 'Try again' }))

    expect(screen.getByText('Recovered')).toBeInTheDocument()
  })
})
