import type { Variant } from '../api/catalog'
import { formatPrice, formatWeight, grindLabel, stockLabel } from '../lib/format'
import { findVariant, grindOptions, weightOptions, type VariantChoice } from '../lib/variants'

interface Props {
  variants: Variant[]
  choice: VariantChoice
  onChange: (choice: VariantChoice) => void
}

function OptionGroup<T extends string | number>({
  legend,
  name,
  options,
  value,
  label,
  onSelect,
}: {
  legend: string
  name: string
  options: T[]
  value: T
  label: (option: T) => string
  onSelect: (option: T) => void
}) {
  return (
    <fieldset>
      <legend className="text-sm font-medium text-stone-800">{legend}</legend>
      <div className="mt-2 flex flex-wrap gap-2">
        {options.map((option) => (
          <label
            key={option}
            className="cursor-pointer rounded-full border border-stone-300 bg-white px-4 py-2 text-sm text-stone-800 has-checked:border-stone-900 has-checked:bg-stone-900 has-checked:text-white has-focus-visible:outline-2 has-focus-visible:outline-offset-2 has-focus-visible:outline-stone-900"
          >
            <input
              type="radio"
              name={name}
              className="sr-only"
              checked={option === value}
              onChange={() => {
                onSelect(option)
              }}
            />
            {label(option)}
          </label>
        ))}
      </div>
    </fieldset>
  )
}

export function VariantPicker({ variants, choice, onChange }: Props) {
  const selected = findVariant(variants, choice)

  const weightLabel = (weightGrams: number) => {
    const variant = findVariant(variants, { grind: choice.grind, weightGrams })
    return variant && !variant.inStock
      ? `${formatWeight(weightGrams)} (sold out)`
      : formatWeight(weightGrams)
  }

  return (
    <div className="flex flex-col gap-5">
      <OptionGroup
        legend="Grind"
        name="grind"
        options={grindOptions(variants)}
        value={choice.grind}
        label={grindLabel}
        onSelect={(grind) => {
          onChange({ ...choice, grind })
        }}
      />
      <OptionGroup
        legend="Bag size"
        name="weight"
        options={weightOptions(variants)}
        value={choice.weightGrams}
        label={weightLabel}
        onSelect={(weightGrams) => {
          onChange({ ...choice, weightGrams })
        }}
      />

      <div aria-live="polite" className="flex items-baseline gap-3">
        {selected ? (
          <>
            <span className="text-2xl font-semibold text-stone-900" data-testid="variant-price">
              {formatPrice(selected.priceCents)}
            </span>
            <span className={selected.inStock ? 'text-stone-700' : 'font-medium text-red-700'}>
              {stockLabel(selected.stock)}
            </span>
          </>
        ) : (
          <span className="text-stone-700">This combination is not available.</span>
        )}
      </div>
    </div>
  )
}
