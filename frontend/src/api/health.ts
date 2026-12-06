import { apiGet } from './client'

export interface Health {
  status: 'ok' | 'error'
  database: 'ok' | 'unreachable'
}

export function fetchHealth(signal?: AbortSignal): Promise<Health> {
  return apiGet<Health>('/health', signal)
}
