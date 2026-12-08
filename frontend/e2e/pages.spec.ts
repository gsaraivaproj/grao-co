import { expect, test } from '@playwright/test'

// What a visitor sees around the purchase: the test-mode notice with the card
// to use, and the app's own page for a URL it does not know (Rails serves the
// app for every page URL; the app decides what is not found).

test('tells every visitor which test card to pay with', async ({ page }) => {
  await page.goto('/')

  const banner = page.getByRole('complementary', { name: 'Test mode' })
  await expect(banner).toContainText('Stripe test mode')
  await expect(banner).toContainText('4242 4242 4242 4242')
})

test('shows a not-found page with a way back for an unknown URL', async ({ page }) => {
  await page.goto('/no/such/page')

  await expect(page.getByRole('heading', { name: 'Not found' })).toBeVisible()
  await page.getByRole('link', { name: 'Browse coffees' }).click()
  await expect(page).toHaveURL(/\/$/)
  await expect(page.getByRole('link', { name: 'Huila Pitalito' }).first()).toBeVisible()
})

test('shows a not-found page for an order link that does not exist', async ({ page }) => {
  await page.goto('/orders/no-such-order-token')

  await expect(page.getByRole('heading', { name: 'Not found' })).toBeVisible()
})
