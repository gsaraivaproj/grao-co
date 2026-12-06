import { screen } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { renderApp } from './test/render'

describe('App routes', () => {
  it('shows a not-found page for an unknown URL, with a way back', async () => {
    const { user, location } = renderApp('/no/such/page')

    expect(screen.getByRole('heading', { name: 'Not found' })).toBeInTheDocument()
    await user.click(screen.getByRole('link', { name: 'Browse coffees' }))

    expect(location()).toBe('/')
  })
})
