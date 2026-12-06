import type { ReactNode } from 'react'

export function Loading({ label }: { label: string }) {
  return (
    <p role="status" className="py-16 text-center text-stone-600">
      {label}
    </p>
  )
}

export function LoadError({ message, onRetry }: { message: string; onRetry: () => void }) {
  return (
    <div role="alert" className="mx-auto max-w-md py-16 text-center">
      <p className="text-stone-800">{message}</p>
      <button type="button" onClick={onRetry} className="btn-primary mt-4">
        Try again
      </button>
    </div>
  )
}

export function EmptyState({ children }: { children: ReactNode }) {
  return <div className="py-16 text-center text-stone-700">{children}</div>
}
