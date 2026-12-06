import { setupServer } from 'msw/node'

// Tests register the handlers they need with server.use(...), so each test
// states the API responses it depends on.
export const server = setupServer()

export const apiUrl = (path: string) => `http://api.test${path}`
