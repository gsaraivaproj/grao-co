// Where the shop ships. Mirrors Order::COUNTRIES on the server, which rejects
// anything else, so a stale copy here can only hide a country, never add one.
export const SHIPPING_COUNTRIES = [
  'PT',
  'ES',
  'FR',
  'DE',
  'IE',
  'IT',
  'NL',
  'BE',
  'LU',
  'AT',
] as const

const names = new Intl.DisplayNames(['en'], { type: 'region' })

export function countryName(code: string): string {
  return names.of(code) ?? code
}
