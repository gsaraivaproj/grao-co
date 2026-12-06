import { config } from '../config'

/** An error answered by the API, carrying its `{ error: { code, message } }` body. */
export class ApiError extends Error {
  readonly status: number
  readonly code: string

  constructor(status: number, code: string, message: string) {
    super(message)
    this.name = 'ApiError'
    this.status = status
    this.code = code
  }
}

interface ErrorBody {
  error?: { code?: string; message?: string }
}

async function errorFrom(response: Response, path: string): Promise<ApiError> {
  const body = (await response.json().catch(() => ({}))) as ErrorBody
  return new ApiError(
    response.status,
    body.error?.code ?? 'http_error',
    body.error?.message ?? `Request to ${path} failed with ${String(response.status)}`,
  )
}

export async function apiGet<T>(path: string, signal?: AbortSignal): Promise<T> {
  const response = await fetch(`${config.apiBaseUrl}${path}`, {
    headers: { Accept: 'application/json' },
    credentials: 'include',
    signal,
  })
  if (!response.ok) throw await errorFrom(response, path)
  return (await response.json()) as T
}

type Method = 'POST' | 'PATCH' | 'DELETE'

/** Sends a write. Bodies are always JSON: the API refuses anything else. */
export async function apiSend<T>(method: Method, path: string, body?: unknown): Promise<T> {
  const response = await fetch(`${config.apiBaseUrl}${path}`, {
    method,
    headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
    credentials: 'include',
    body: body === undefined ? null : JSON.stringify(body),
  })
  if (!response.ok) throw await errorFrom(response, path)
  return (await response.json()) as T
}

export function isNotFound(error: unknown): boolean {
  return error instanceof ApiError && error.status === 404
}
