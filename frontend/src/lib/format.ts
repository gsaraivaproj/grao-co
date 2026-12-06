import type { Grind, Roast } from '../api/catalog'

// The shop sells in euros; amounts arrive from the API as integer cents.
const euros = new Intl.NumberFormat('en-IE', { style: 'currency', currency: 'EUR' })

export function formatPrice(cents: number): string {
  return euros.format(cents / 100)
}

export function formatWeight(grams: number): string {
  return grams >= 1000 ? `${String(grams / 1000)} kg` : `${String(grams)} g`
}

const GRIND_LABELS: Record<Grind, string> = {
  whole_bean: 'Whole bean',
  filter: 'Filter',
  espresso: 'Espresso',
}

export function grindLabel(grind: Grind): string {
  return GRIND_LABELS[grind]
}

const ROAST_LABELS: Record<Roast, string> = { light: 'Light', medium: 'Medium', dark: 'Dark' }

export function roastLabel(roast: Roast): string {
  return ROAST_LABELS[roast]
}

export function stockLabel(stock: number): string {
  if (stock === 0) return 'Sold out'
  if (stock <= 5) return `Only ${String(stock)} left`
  return 'In stock'
}

const time = new Intl.DateTimeFormat('en-IE', { hour: '2-digit', minute: '2-digit' })

/** "14:32" for an ISO timestamp, in the buyer's own time zone. */
export function formatTime(iso: string): string {
  return time.format(new Date(iso))
}
