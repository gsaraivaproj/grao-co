import { defineConfig, devices } from '@playwright/test'

// End-to-end tests against the real app and Stripe's test mode. Run them with
// `bin/e2e` from the repository root: it starts the API, Vite and
// `stripe listen` and sets E2E_BASE_URL. Not part of CI (they need real keys).
export default defineConfig({
  testDir: './e2e',
  // Each test buys real (test-mode) coffee from one shared catalog; one at a time
  // keeps their stock and Stripe calls from interfering.
  workers: 1,
  fullyParallel: false,
  forbidOnly: true,
  retries: 0,
  // Stripe's iframes and webhooks take a few seconds each.
  timeout: 90_000,
  expect: { timeout: 15_000 },
  reporter: [['list'], ['html', { open: 'never', outputFolder: 'playwright-report' }]],
  outputDir: 'test-results',
  use: {
    baseURL: process.env.E2E_BASE_URL ?? 'http://localhost:5174',
    locale: 'en-GB',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
})
