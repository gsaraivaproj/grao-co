import axe from 'axe-core'

/** Runs axe on a rendered tree and returns the rule ids that failed. */
export async function axeViolations(container: Element): Promise<string[]> {
  const results = await axe.run(container, {
    // jsdom does no layout, so contrast cannot be measured here.
    rules: { 'color-contrast': { enabled: false } },
  })
  return results.violations.map((violation) => `${violation.id}: ${violation.help}`)
}
