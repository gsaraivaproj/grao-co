import type { CheckoutDetails } from '../api/orders'
import { SHIPPING_COUNTRIES } from './countries'

export type Field = 'email' | 'name' | 'line1' | 'line2' | 'city' | 'postalCode' | 'country'
export type Values = Record<Field, string>
export type Errors = Partial<Record<Field, string>>

export const EMPTY_VALUES: Values = {
  email: '',
  name: '',
  line1: '',
  line2: '',
  city: '',
  postalCode: '',
  country: 'PT',
}

export const FIELD_ORDER: Field[] = [
  'email',
  'name',
  'line1',
  'line2',
  'city',
  'postalCode',
  'country',
]

// Deliberately loose: the server has the final say, this only catches typos.
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const POSTAL_CODE = /^[A-Za-z0-9][A-Za-z0-9 -]{1,10}$/

export function validate(values: Values): Errors {
  const errors: Errors = {}
  const email = values.email.trim()
  if (!email) errors.email = 'Enter your email address.'
  else if (!EMAIL.test(email)) errors.email = 'Enter an email address like name@example.com.'
  if (!values.name.trim()) errors.name = 'Enter the name for the delivery.'
  if (!values.line1.trim()) errors.line1 = 'Enter the street and number.'
  if (!values.city.trim()) errors.city = 'Enter the town or city.'
  const postalCode = values.postalCode.trim()
  if (!postalCode) errors.postalCode = 'Enter the postal code.'
  else if (!POSTAL_CODE.test(postalCode)) errors.postalCode = 'Enter a valid postal code.'
  if (!(SHIPPING_COUNTRIES as readonly string[]).includes(values.country))
    errors.country = 'Choose a country we ship to.'
  return errors
}

export function toDetails(values: Values): CheckoutDetails {
  return {
    email: values.email.trim(),
    shipping: {
      name: values.name.trim(),
      line1: values.line1.trim(),
      line2: values.line2.trim(),
      city: values.city.trim(),
      postalCode: values.postalCode.trim(),
      country: values.country,
    },
  }
}
