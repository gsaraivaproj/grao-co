import { Component, type ErrorInfo, type ReactNode } from 'react'

interface Props {
  children: ReactNode
}

interface State {
  error: Error | null
}

/** Catches render errors below it so one broken screen does not blank the whole app. */
export class ErrorBoundary extends Component<Props, State> {
  override state: State = { error: null }

  static getDerivedStateFromError(error: Error): State {
    return { error }
  }

  override componentDidCatch(error: Error, info: ErrorInfo) {
    console.error(error, info.componentStack)
  }

  reset = () => {
    this.setState({ error: null })
  }

  override render() {
    if (this.state.error) {
      return (
        <div role="alert" className="mx-auto max-w-md py-16 text-center">
          <h1 className="text-2xl font-semibold text-stone-900">Something went wrong</h1>
          <p className="mt-2 text-stone-700">This page hit an unexpected error.</p>
          <button type="button" onClick={this.reset} className="btn-primary mt-6">
            Try again
          </button>
        </div>
      )
    }
    return this.props.children
  }
}
