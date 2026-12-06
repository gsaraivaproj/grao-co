import { describe, expect, it } from 'vitest'
import { huila } from '../test/fixtures'
import { grindOptions, initialChoice, weightOptions } from './variants'

describe('variant helpers', () => {
  it('lists grinds in shop order and weights from small to large', () => {
    expect(grindOptions([...huila.variants].reverse())).toEqual([
      'whole_bean',
      'filter',
      'espresso',
    ])
    expect(weightOptions([...huila.variants].reverse())).toEqual([250, 1000])
  })

  it('starts on the first variant in stock', () => {
    const variants = huila.variants.map((variant) =>
      variant.weightGrams === 250 && variant.grind === 'whole_bean'
        ? { ...variant, stock: 0, inStock: false }
        : variant,
    )

    expect(initialChoice(variants)).toEqual({ grind: 'filter', weightGrams: 250 })
  })

  it('falls back to the first variant when everything is sold out', () => {
    const soldOut = huila.variants.map((variant) => ({ ...variant, stock: 0, inStock: false }))

    expect(initialChoice(soldOut)).toEqual({ grind: 'whole_bean', weightGrams: 250 })
  })

  it('has no choice for a product without variants', () => {
    expect(initialChoice([])).toBeUndefined()
  })
})
