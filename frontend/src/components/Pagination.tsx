interface Props {
  page: number
  totalPages: number
  onChange: (page: number) => void
}

/** Renders nothing for a single page, so there are never buttons that cannot do anything. */
export function Pagination({ page, totalPages, onChange }: Props) {
  if (totalPages <= 1) return null

  return (
    <nav aria-label="Pagination" className="mt-8 flex items-center justify-center gap-4">
      <button
        type="button"
        className="btn-secondary"
        disabled={page <= 1}
        onClick={() => {
          onChange(page - 1)
        }}
      >
        Previous
      </button>
      <span className="text-sm text-stone-700">
        Page {page} of {totalPages}
      </span>
      <button
        type="button"
        className="btn-secondary"
        disabled={page >= totalPages}
        onClick={() => {
          onChange(page + 1)
        }}
      >
        Next
      </button>
    </nav>
  )
}
