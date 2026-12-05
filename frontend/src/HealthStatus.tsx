import { useEffect, useState } from 'react'
import { fetchHealth } from './api/health'

type State = { kind: 'loading' } | { kind: 'up' } | { kind: 'down' }

export function HealthStatus() {
  const [state, setState] = useState<State>({ kind: 'loading' })

  useEffect(() => {
    const controller = new AbortController()

    fetchHealth(controller.signal)
      .then((health) => {
        setState({ kind: health.database === 'ok' ? 'up' : 'down' })
      })
      .catch((error: unknown) => {
        if (!controller.signal.aborted) {
          console.error(error)
          setState({ kind: 'down' })
        }
      })

    return () => {
      controller.abort()
    }
  }, [])

  return (
    <p role="status" className="text-sm text-stone-600">
      {state.kind === 'loading' && 'Checking the API…'}
      {state.kind === 'up' && 'API and database are up.'}
      {state.kind === 'down' && 'The API is not reachable right now.'}
    </p>
  )
}
