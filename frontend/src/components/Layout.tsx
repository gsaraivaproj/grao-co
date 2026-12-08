import { Link, Outlet, useLocation } from 'react-router'
import { CartButton } from '../cart/CartButton'
import { CartDrawer } from '../cart/CartDrawer'
import { CartDrawerProvider } from '../cart/CartDrawerContext'
import { ErrorBoundary } from './ErrorBoundary'
import { TestModeBanner } from './TestModeBanner'

export function Layout() {
  const location = useLocation()

  return (
    <CartDrawerProvider>
      <div className="flex min-h-screen flex-col">
        <a
          href="#main"
          className="sr-only focus:not-sr-only focus:absolute focus:left-4 focus:top-4 focus:rounded focus:bg-white focus:px-3 focus:py-2"
        >
          Skip to content
        </a>
        <TestModeBanner />
        <header className="border-b border-stone-200 bg-white">
          <div className="mx-auto flex max-w-6xl items-center justify-between px-6 py-4">
            <Link to="/" className="text-2xl font-semibold tracking-tight text-stone-900">
              Grão &amp; Co.
            </Link>
            <CartButton />
          </div>
        </header>
        <main id="main" className="mx-auto w-full max-w-6xl flex-1 px-6 py-8">
          {/* Keyed by path so moving to another page clears a previous crash. */}
          <ErrorBoundary key={location.pathname}>
            <Outlet />
          </ErrorBoundary>
        </main>
        <footer className="border-t border-stone-200 py-6 text-center text-sm text-stone-600">
          Roasted in small batches. Payments run in Stripe test mode: no real cards are charged.
        </footer>
      </div>
      <CartDrawer />
    </CartDrawerProvider>
  )
}
