import { useId, useRef, useState, type SubmitEvent } from 'react'
import type { CheckoutDetails } from '../api/orders'
import { SHIPPING_COUNTRIES, countryName } from './countries'
import { EMPTY_VALUES, FIELD_ORDER, toDetails, validate, type Field, type Values } from './shipping'

/**
 * Contact and delivery details. Validates on submit, then live on every change
 * so a message disappears as soon as the field is fixed; focus goes to the
 * first field that needs attention.
 */
export function ShippingForm({
  onSubmit,
  isSubmitting,
}: {
  onSubmit: (details: CheckoutDetails) => void
  isSubmitting: boolean
}) {
  const [values, setValues] = useState<Values>(EMPTY_VALUES)
  const [submitted, setSubmitted] = useState(false)
  const errors = submitted ? validate(values) : {}
  const form = useRef<HTMLFormElement>(null)

  const change = (field: Field) => (value: string) => {
    setValues((current) => ({ ...current, [field]: value }))
  }

  const submit = (event: SubmitEvent) => {
    event.preventDefault()
    setSubmitted(true)
    const found = validate(values)
    const first = FIELD_ORDER.find((field) => found[field])
    if (first) {
      form.current?.querySelector<HTMLElement>(`[name="${first}"]`)?.focus()
      return
    }
    onSubmit(toDetails(values))
  }

  return (
    <form
      ref={form}
      noValidate
      onSubmit={submit}
      aria-label="Delivery details"
      className="space-y-5"
    >
      <fieldset className="space-y-4">
        <legend className="text-lg font-semibold">Contact</legend>
        <TextField
          label="Email"
          name="email"
          type="email"
          autoComplete="email"
          hint="We send the order confirmation here."
          value={values.email}
          error={errors.email}
          onChange={change('email')}
        />
      </fieldset>

      <fieldset className="space-y-4">
        <legend className="text-lg font-semibold">Delivery address</legend>
        <TextField
          label="Full name"
          name="name"
          autoComplete="name"
          value={values.name}
          error={errors.name}
          onChange={change('name')}
        />
        <TextField
          label="Street and number"
          name="line1"
          autoComplete="address-line1"
          value={values.line1}
          error={errors.line1}
          onChange={change('line1')}
        />
        <TextField
          label="Apartment, floor (optional)"
          name="line2"
          autoComplete="address-line2"
          required={false}
          value={values.line2}
          error={errors.line2}
          onChange={change('line2')}
        />
        <div className="grid gap-4 sm:grid-cols-2">
          <TextField
            label="Postal code"
            name="postalCode"
            autoComplete="postal-code"
            value={values.postalCode}
            error={errors.postalCode}
            onChange={change('postalCode')}
          />
          <TextField
            label="Town or city"
            name="city"
            autoComplete="address-level2"
            value={values.city}
            error={errors.city}
            onChange={change('city')}
          />
        </div>
        <CountryField value={values.country} error={errors.country} onChange={change('country')} />
      </fieldset>

      <button type="submit" className="btn-primary w-full" disabled={isSubmitting}>
        {isSubmitting ? 'Reserving your coffee…' : 'Continue to payment'}
      </button>
    </form>
  )
}

function TextField({
  label,
  name,
  value,
  error,
  hint,
  onChange,
  type = 'text',
  autoComplete,
  required = true,
}: {
  label: string
  name: Field
  value: string
  error: string | undefined
  hint?: string
  onChange: (value: string) => void
  type?: 'text' | 'email'
  autoComplete: string
  required?: boolean
}) {
  const id = useId()
  const describedBy = [hint && `${id}-hint`, error && `${id}-error`].filter(Boolean).join(' ')

  return (
    <div>
      <label htmlFor={id} className="block font-medium text-stone-800">
        {label}
      </label>
      {hint && (
        <p id={`${id}-hint`} className="text-sm text-stone-600">
          {hint}
        </p>
      )}
      <input
        id={id}
        name={name}
        type={type}
        autoComplete={autoComplete}
        required={required}
        value={value}
        aria-invalid={error ? true : undefined}
        aria-describedby={describedBy || undefined}
        onChange={(event) => {
          onChange(event.target.value)
        }}
        className={`mt-1 w-full rounded-lg border bg-white px-3 py-2 ${
          error ? 'border-red-600' : 'border-stone-300'
        }`}
      />
      {error && (
        <p id={`${id}-error`} className="mt-1 text-sm text-red-700">
          {error}
        </p>
      )}
    </div>
  )
}

function CountryField({
  value,
  error,
  onChange,
}: {
  value: string
  error: string | undefined
  onChange: (value: string) => void
}) {
  const id = useId()
  return (
    <div>
      <label htmlFor={id} className="block font-medium text-stone-800">
        Country
      </label>
      <select
        id={id}
        name="country"
        autoComplete="country"
        value={value}
        aria-invalid={error ? true : undefined}
        aria-describedby={error ? `${id}-error` : undefined}
        onChange={(event) => {
          onChange(event.target.value)
        }}
        className="mt-1 w-full rounded-lg border border-stone-300 bg-white px-3 py-2"
      >
        {SHIPPING_COUNTRIES.map((code) => (
          <option key={code} value={code}>
            {countryName(code)}
          </option>
        ))}
      </select>
      {error && (
        <p id={`${id}-error`} className="mt-1 text-sm text-red-700">
          {error}
        </p>
      )}
    </div>
  )
}
