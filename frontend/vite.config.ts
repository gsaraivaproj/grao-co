/// <reference types="vitest/config" />
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig, loadEnv } from 'vite'

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')

  return {
    plugins: [react(), tailwindcss()],
    server: {
      // In development the browser talks to Vite only; Vite forwards /api to Rails,
      // along with the coffee artwork Rails serves from public/, so the API needs no
      // CORS setup and the frontend uses relative URLs.
      proxy: {
        '/api': env.API_PROXY_TARGET || 'http://localhost:3000',
        '/artwork': env.API_PROXY_TARGET || 'http://localhost:3000',
      },
    },
    test: {
      environment: 'jsdom',
      setupFiles: ['./src/test/setup.ts'],
      // e2e/ holds the Playwright tests, which run against the real app (bin/e2e).
      include: ['src/**/*.test.{ts,tsx}'],
      restoreMocks: true,
      env: {
        VITE_API_BASE_URL: 'http://api.test',
        VITE_STRIPE_PUBLISHABLE_KEY: 'pk_test_fake',
      },
    },
  }
})
