import { expect, type Page, type Request } from '@playwright/test';

// Helpers for the Glance pages. Specs start from `test` of ./session (`as('teo')` gives a signed-in page).

// Console errors and uncaught exceptions of the page, so a spec can end with `expect(errors).toEqual([])`.
export function watchErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on('console', (msg) => {
    if (msg.type() === 'error') errors.push(`console: ${msg.text()}`);
  });
  page.on('pageerror', (error) => errors.push(`exception: ${error.message}`));
  return errors;
}

// The data requests the app makes ("/glance/api/<page>?..."), as they happen.
export function watchApi(page: Page): Request[] {
  const seen: Request[] = [];
  page.on('request', (request) => {
    if (new URL(request.url()).pathname.startsWith('/glance/api/')) seen.push(request);
  });
  return seen;
}

// Opens a Glance address and waits until the shell has its numbers (the "Updated" stamp is there).
export async function openGlance(page: Page, path = '/glance'): Promise<void> {
  await page.goto(path);
  await expect(page.getByTestId('stamp')).toBeVisible();
}

// Opens a filter select of the top bar ("Project", "Period") and picks an option by its text.
export async function choose(page: Page, filter: 'Project' | 'Period', option: string): Promise<void> {
  await page.getByRole('combobox', { name: filter }).click();
  await page.getByRole('option', { name: option, exact: true }).click();
}

export const tab = (page: Page, name: 'Overview' | 'Initiatives' | 'Team') => page.getByRole('tab', { name });
