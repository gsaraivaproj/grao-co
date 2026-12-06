import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it, vi } from 'vitest'
import { axeViolations } from '../test/axe'
import { ShippingForm } from './ShippingForm'

function setup() {
  const onSubmit = vi.fn()
  const user = userEvent.setup()
  const view = render(<ShippingForm onSubmit={onSubmit} isSubmitting={false} />)
  return { onSubmit, user, ...view }
}

async function fillValidAddress(user: ReturnType<typeof userEvent.setup>) {
  await user.type(screen.getByLabelText('Email'), '  ana@example.com ')
  await user.type(screen.getByLabelText('Full name'), 'Ana Ribeiro')
  await user.type(screen.getByLabelText('Street and number'), 'Rua das Flores 12')
  await user.type(screen.getByLabelText('Postal code'), '4050-262')
  await user.type(screen.getByLabelText('Town or city'), 'Porto')
}

describe('ShippingForm', () => {
  it('names every missing field on submit, focuses the first one and sends nothing', async () => {
    const { onSubmit, user } = setup()

    await user.click(screen.getByRole('button', { name: 'Continue to payment' }))

    expect(onSubmit).not.toHaveBeenCalled()
    expect(screen.getByLabelText('Email')).toHaveFocus()
    expect(screen.getByLabelText('Email')).toHaveAccessibleDescription(
      'We send the order confirmation here. Enter your email address.',
    )
    expect(screen.getByLabelText('Full name')).toBeInvalid()
    expect(screen.getByLabelText('Full name')).toHaveAccessibleDescription(
      'Enter the name for the delivery.',
    )
    expect(screen.getByText('Enter the street and number.')).toBeInTheDocument()
    expect(screen.getByText('Enter the postal code.')).toBeInTheDocument()
    expect(screen.getByText('Enter the town or city.')).toBeInTheDocument()
    expect(screen.getByLabelText('Apartment, floor (optional)')).toBeValid()
  })

  it('catches a mistyped email and clears the message once it is fixed', async () => {
    const { onSubmit, user } = setup()
    await fillValidAddress(user)
    await user.clear(screen.getByLabelText('Email'))
    await user.type(screen.getByLabelText('Email'), 'ana@example')

    await user.click(screen.getByRole('button', { name: 'Continue to payment' }))

    expect(screen.getByText('Enter an email address like name@example.com.')).toBeInTheDocument()
    expect(screen.getByLabelText('Email')).toHaveFocus()
    await user.type(screen.getByLabelText('Email'), '.pt')
    expect(screen.queryByText('Enter an email address like name@example.com.')).toBeNull()
    expect(onSubmit).not.toHaveBeenCalled()
  })

  it('sends the details trimmed, with the optional line empty and the chosen country', async () => {
    const { onSubmit, user } = setup()
    await fillValidAddress(user)
    await user.selectOptions(screen.getByLabelText('Country'), 'Spain')

    await user.click(screen.getByRole('button', { name: 'Continue to payment' }))

    expect(onSubmit).toHaveBeenCalledWith({
      email: 'ana@example.com',
      shipping: {
        name: 'Ana Ribeiro',
        line1: 'Rua das Flores 12',
        line2: '',
        city: 'Porto',
        postalCode: '4050-262',
        country: 'ES',
      },
    })
  })

  it('offers only the countries the shop ships to, Portugal first', () => {
    setup()

    const options = screen.getAllByRole('option').map((option) => option.textContent)

    expect(options[0]).toBe('Portugal')
    expect(options).toHaveLength(10)
    expect(options).not.toContain('United States')
  })

  it('says it is reserving the coffee while the order is being created', () => {
    render(<ShippingForm onSubmit={vi.fn()} isSubmitting />)

    expect(screen.getByRole('button', { name: 'Reserving your coffee…' })).toBeDisabled()
  })

  it('has no detectable accessibility violations, including with errors shown', async () => {
    const { user, container } = setup()
    await user.click(screen.getByRole('button', { name: 'Continue to payment' }))

    expect(await axeViolations(container)).toEqual([])
  })
})
