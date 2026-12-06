import { Link } from 'react-router'

export function NotFoundPage({ message = "We couldn't find that page." }: { message?: string }) {
  return (
    <div className="mx-auto max-w-md py-16 text-center">
      <h1 className="text-2xl font-semibold text-stone-900">Not found</h1>
      <p className="mt-2 text-stone-700">{message}</p>
      <Link to="/" className="btn-primary mt-6">
        Browse coffees
      </Link>
    </div>
  )
}
