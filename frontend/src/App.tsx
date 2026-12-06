import { HealthStatus } from './HealthStatus'

export function App() {
  return (
    <main className="mx-auto flex min-h-screen max-w-2xl flex-col justify-center gap-4 px-6">
      <h1 className="text-4xl font-semibold tracking-tight text-stone-900">Grão &amp; Co.</h1>
      <p className="text-lg text-stone-700">
        Single-origin coffee, roasted in small batches and ground the way you brew.
      </p>
      <HealthStatus />
    </main>
  )
}
