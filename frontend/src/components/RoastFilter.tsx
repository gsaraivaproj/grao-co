import { ROASTS, type Roast } from '../api/catalog'
import { roastLabel } from '../lib/format'

interface Props {
  value: Roast | undefined
  onChange: (roast: Roast | undefined) => void
}

const OPTIONS: { value: Roast | undefined; label: string }[] = [
  { value: undefined, label: 'All roasts' },
  ...ROASTS.map((roast) => ({ value: roast, label: roastLabel(roast) })),
]

export function RoastFilter({ value, onChange }: Props) {
  return (
    <div role="group" aria-label="Filter by roast" className="flex flex-wrap gap-2">
      {OPTIONS.map((option) => {
        const selected = option.value === value
        return (
          <button
            key={option.label}
            type="button"
            aria-pressed={selected}
            onClick={() => {
              onChange(option.value)
            }}
            className={
              selected
                ? 'rounded-full bg-stone-900 px-4 py-1.5 text-sm font-medium text-white'
                : 'rounded-full border border-stone-300 bg-white px-4 py-1.5 text-sm font-medium text-stone-800 hover:border-stone-500'
            }
          >
            {option.label}
          </button>
        )
      })}
    </div>
  )
}
