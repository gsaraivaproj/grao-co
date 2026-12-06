import { config } from '../config'

export class ApiError extends Error {
  readonly status: number

  constructor(status: number, message: string) {
    super(message)
    this.name = 'ApiError'
    this.status = status
  }
}

export async function apiGet<T>(path: string, signal?: AbortSignal): Promise<T> {
  const response = await fetch(`${config.apiBaseUrl}${path}`, {
    headers: { Accept: 'application/json' },
    credentials: 'include',
    signal,
  })

  if (!response.ok) {
    throw new ApiError(response.status, `GET ${path} failed with ${String(response.status)}`)
  }

  return (await response.json()) as T
}
