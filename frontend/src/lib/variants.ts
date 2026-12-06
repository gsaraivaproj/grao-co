import { GRINDS, type Grind, type Variant } from '../api/catalog'

export interface VariantChoice {
  grind: Grind
  weightGrams: number
}

export function grindOptions(variants: Variant[]): Grind[] {
  return GRINDS.filter((grind) => variants.some((variant) => variant.grind === grind))
}

export function weightOptions(variants: Variant[]): number[] {
  return [...new Set(variants.map((variant) => variant.weightGrams))].sort((a, b) => a - b)
}

export function findVariant(variants: Variant[], choice: VariantChoice): Variant | undefined {
  return variants.find(
    (variant) => variant.grind === choice.grind && variant.weightGrams === choice.weightGrams,
  )
}

/** Starts on the first variant that can be bought, in the order the options are shown. */
export function initialChoice(variants: Variant[]): VariantChoice | undefined {
  const ordered = weightOptions(variants).flatMap((weightGrams) =>
    grindOptions(variants).flatMap((grind) => findVariant(variants, { grind, weightGrams }) ?? []),
  )
  const variant = ordered.find((candidate) => candidate.inStock) ?? ordered[0]
  return variant && { grind: variant.grind, weightGrams: variant.weightGrams }
}
