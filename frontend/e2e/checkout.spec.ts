import { expect, test, type Page } from '@playwright/test'

// The whole purchase against the real app and Stripe's test mode: the card is
// typed into Stripe's Payment Element, Stripe's webhook reaches the API through
// `stripe listen`, and only then does the order page say the order is paid.
// Test cards: https://docs.stripe.com/testing

const CARDS = {
  visa: '4242 4242 4242 4242',
  declined: '4000 0000 0000 0002',
  threeDSecure: '4000 0025 0000 3155',
} as const

test('pays with a card and shows the order as paid once the webhook arrives', async ({ page }) => {
  const order = await startCheckout(page, 'Huila Pitalito')
  await payWith(page, CARDS.visa)

  await expect(page).toHaveURL(orderPage(order.token))
  await expect(page.getByRole('heading', { name: 'Thank you, your order is confirmed' })).toBeVisible()
  await expect(page.getByText('Visa ending in 4242')).toBeVisible()
  // The server emptied the cart when the payment was confirmed.
  await expect(page.getByRole('button', { name: 'Cart, 0 items' })).toBeVisible()
})

test('keeps the buyer on the payment step after a decline, and takes another card', async ({
  page,
}) => {
  const order = await startCheckout(page, 'Yirgacheffe Kochere')
  await payWith(page, CARDS.declined)

  await expect(page.getByRole('form', { name: 'Payment' }).getByRole('alert')).toContainText(
    /declined/i,
  )
  // Stripe's payment_failed webhook marks the order failed; the stock stays held.
  await expect.poll(() => orderStatus(page, order.token)).toBe('failed')

  await fillCard(page, CARDS.visa)
  await page.getByRole('button', { name: /^Pay / }).click()

  await expect(page).toHaveURL(orderPage(order.token))
  await expect(page.getByRole('heading', { name: 'Thank you, your order is confirmed' })).toBeVisible()
})

test('completes a 3-D Secure challenge before the order is paid', async ({ page }) => {
  const order = await startCheckout(page, 'Cerrado Mineiro')
  await payWith(page, CARDS.threeDSecure)

  await completeThreeDSecure(page)

  await expect(page).toHaveURL(orderPage(order.token))
  await expect(page.getByRole('heading', { name: 'Thank you, your order is confirmed' })).toBeVisible()
})

// Browses from the catalog to the product, adds a bag, goes through the cart to
// checkout and fills in the delivery details. Returns the order the API created.
async function startCheckout(page: Page, coffee: string): Promise<{ token: string }> {
  await page.goto('/')
  await page.getByRole('link', { name: coffee }).first().click()
  await expect(page.getByRole('heading', { level: 1, name: coffee })).toBeVisible()
  await page.getByRole('button', { name: 'Add to cart' }).click()

  const drawer = page.getByRole('dialog', { name: /cart/i })
  await expect(drawer).toContainText(coffee)
  await drawer.getByRole('link', { name: 'Checkout' }).click()

  const form = page.getByRole('form', { name: 'Delivery details' })
  await form.getByLabel('Email').fill('ana@example.com')
  await form.getByLabel('Full name').fill('Ana Ribeiro')
  await form.getByLabel('Street and number').fill('Rua das Flores 12')
  await form.getByLabel('Postal code').fill('4050-262')
  await form.getByLabel('Town or city').fill('Porto')
  await form.getByLabel('Country').selectOption('PT')

  const created = page.waitForResponse(
    (response) => response.url().endsWith('/api/checkout') && response.request().method() === 'POST',
  )
  await form.getByRole('button', { name: 'Continue to payment' }).click()
  const response = await created
  expect(response.status()).toBe(201)
  const body = (await response.json()) as { order: { token: string } }
  return body.order
}

async function payWith(page: Page, card: string) {
  await fillCard(page, card)
  await page.getByRole('button', { name: /^Pay / }).click()
}

// Stripe's Payment Element lives in an iframe served by js.stripe.com.
async function fillCard(page: Page, card: string) {
  const element = page.locator('iframe[title="Secure payment input frame"]').first().contentFrame()
  await element.getByRole('textbox', { name: 'Card number' }).fill(card)
  await element.getByRole('textbox', { name: /^Expir/ }).fill('12 / 34')
  await element.getByRole('textbox', { name: 'Security code', exact: true }).fill('123')
  // Shown for some countries only (the Payment Element picks one from the locale).
  const postal = element.getByRole('textbox', { name: /^(Postal code|ZIP)/ })
  if (await postal.isVisible()) await postal.fill('4050-262')
}

// The test bank's challenge page is nested a few iframes deep inside Stripe's
// modal and draws its buttons after it loads: keep looking for a visible
// "Complete" in any frame and click it until the challenge is gone.
async function completeThreeDSecure(page: Page) {
  await expect(async () => {
    const button = await visibleButtonInAnyFrame(page, /^complete/i)
    if (!button) throw new Error('3-D Secure challenge not shown yet')
    await button.click({ timeout: 5_000 })
    await expect
      .poll(async () => (await visibleButtonInAnyFrame(page, /^complete/i)) === null, { timeout: 5_000 })
      .toBe(true)
  }).toPass({ timeout: 45_000 })
}

async function visibleButtonInAnyFrame(page: Page, name: RegExp) {
  for (const frame of page.frames()) {
    const button = frame.getByRole('button', { name }).first()
    if (await button.isVisible().catch(() => false)) return button
  }
  return null
}

async function orderStatus(page: Page, token: string): Promise<string> {
  const response = await page.request.get(`/api/orders/${token}`)
  const body = (await response.json()) as { order: { status: string } }
  return body.order.status
}

function orderPage(token: string): RegExp {
  return new RegExp(`/orders/${token}(\\?|$)`)
}
