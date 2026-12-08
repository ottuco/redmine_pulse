import { expect } from '@playwright/test';
import { choose, openGlance, tab, watchApi, watchErrors } from '../helpers/glance';
import { test } from '../helpers/session';

// Seed (test/e2e_seed.rb): project Atlas with Atlas API and Atlas Web below it; teo is a developer in all three, mira
// an administrator, zed an active user who is a member of nothing.

test('shell: three tabs, Overview selected, the mark goes back to Redmine', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openGlance(page);

  await expect(page.getByRole('tab')).toHaveText(['Overview', 'Initiatives', 'Team']);
  await expect(tab(page, 'Overview')).toHaveAttribute('aria-selected', 'true');
  await expect(tab(page, 'Team')).toHaveAttribute('aria-selected', 'false');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Overview');

  const mark = page.getByRole('link', { name: 'Back to Redmine' });
  await expect(mark).toContainText('Glance');
  expect(new URL((await mark.getAttribute('href')) ?? '').pathname).toBe('/');

  await expect(page.getByText('You see only tickets you can open in Redmine.')).toBeVisible();
  await expect(page.getByText('Counted from Redmine every 5 minutes.')).toBeVisible();
  expect(errors).toEqual([]);
});

test('shell: main is a landmark, its tab panel is not an extra tab stop, and a bad period is dropped', async ({ as }) => {
  const page = await as('teo');
  await openGlance(page, '/glance?days=14');
  // anything but 7 or 30 is read as 7 and leaves the address
  await expect(page).not.toHaveURL(/days=/);
  await expect(page.getByRole('combobox', { name: 'Period' })).toHaveText('Last 7 days');

  const main = page.getByRole('main');
  await expect(main).toHaveCount(1);
  const panel = main.getByRole('tabpanel');
  await expect(panel).toHaveCount(1);
  await expect(panel).toHaveAttribute('tabindex', '-1');
  await expect(tab(page, 'Overview')).toHaveAttribute('aria-controls', (await panel.getAttribute('id')) ?? '');
});

test('shell: tabs switch without a page load and keep the filters', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openGlance(page);
  await page.evaluate(() => { (window as unknown as { __glanceLoaded: boolean }).__glanceLoaded = true; });

  await tab(page, 'Team').click();
  await expect(page).toHaveURL(/\/glance\/team$/);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Team');
  await expect(tab(page, 'Team')).toHaveAttribute('aria-selected', 'true');

  await choose(page, 'Period', 'Last 30 days');
  await expect(page).toHaveURL(/\/glance\/team\?days=30$/);
  await tab(page, 'Initiatives').click();
  await expect(page).toHaveURL(/\/glance\/initiatives\?days=30$/);
  await tab(page, 'Overview').click();
  await expect(page).toHaveURL(/\/glance\/\?days=30$/);

  // the same page document all along: nothing was reloaded
  expect(await page.evaluate(() => (window as unknown as { __glanceLoaded?: boolean }).__glanceLoaded)).toBe(true);
  await page.goBack();
  await expect(page).toHaveURL(/\/glance\/initiatives\?days=30$/);
  await expect(tab(page, 'Initiatives')).toHaveAttribute('aria-selected', 'true');
  expect(errors).toEqual([]);
});

test('shell: the period select adds days=30 to the address and to the data request', async ({ as }) => {
  const page = await as('teo');
  const requests = watchApi(page);
  await openGlance(page);
  expect(requests.map((r) => new URL(r.url()).search)).toEqual(['?days=7']);

  await expect(page.getByRole('combobox', { name: 'Period' })).toHaveText('Last 7 days');
  const next = page.waitForRequest((r) => r.url().includes('/glance/api/overview?days=30'));
  await choose(page, 'Period', 'Last 30 days');
  await next;
  await expect(page).toHaveURL(/\/glance\/\?days=30$/);
  await expect(page.getByRole('combobox', { name: 'Period' })).toHaveText('Last 30 days');

  // back to 7 days leaves the address clean
  await choose(page, 'Period', 'Last 7 days');
  await expect(page).not.toHaveURL(/days=/);
});

test('shell: the project select lists the tree and filters the request', async ({ as }) => {
  const page = await as('teo');
  const requests = watchApi(page);
  await openGlance(page);

  await page.getByRole('combobox', { name: 'Project' }).click();
  await expect(page.getByRole('option')).toHaveText(['Atlas', 'Atlas API', 'Atlas Web']);
  await page.getByRole('option', { name: 'Atlas API', exact: true }).click();
  await expect(page).toHaveURL(/\/glance\/\?project=atlas-api$/);
  await expect(page.getByRole('combobox', { name: 'Project' })).toHaveText('Atlas API');
  await expect.poll(() => requests.some((r) => r.url().includes('/glance/api/overview?days=7&project=atlas-api'))).toBe(true);

  // a shared link opens with the filter set, and the filter survives a tab change
  await page.goto('/glance/team?project=atlas-web&days=30&role=qa');
  await expect(page.getByRole('combobox', { name: 'Project' })).toHaveText('Atlas Web');
  await expect(page.getByRole('combobox', { name: 'Period' })).toHaveText('Last 30 days');
  await tab(page, 'Overview').click();
  await expect(page).toHaveURL(/\/glance\/\?days=30&project=atlas-web&role=qa$/);

  // choosing the whole tree again drops the filter; the Initiatives page is across all projects
  await choose(page, 'Project', 'Atlas');
  await expect(page).not.toHaveURL(/project=/);
  await tab(page, 'Initiatives').click();
  await expect(page.getByRole('combobox', { name: 'Project' })).toBeDisabled();
});

test('shell: the stamp says how old the numbers are and recounts once the server allows it', async ({ as }) => {
  const page = await as('teo');
  await page.clock.install();
  const requests = watchApi(page);
  await page.goto('/glance');
  const stamp = page.getByTestId('stamp');
  await expect(stamp).toHaveText('Updated just now');
  // just counted: a recount is not allowed yet
  await expect(stamp).toHaveAttribute('aria-disabled', 'true');
  await stamp.click({ force: true });
  expect(requests).toHaveLength(1);

  // a minute and a half later (the page's clock, not the server's): older numbers, a recount is allowed
  await page.clock.fastForward('01:30');
  await expect(stamp).toHaveText('Updated 1 min ago');
  await expect(stamp).toHaveAttribute('aria-disabled', 'false');
  const recount = page.waitForRequest((r) => r.url().includes('/glance/api/overview?days=7&refresh=1'));
  await stamp.click();
  await recount;
});

test('shell: the font, the script and the stylesheet are served', async ({ as }) => {
  const page = await as('teo');
  const seen = new Map<string, number>();
  page.on('response', (response) => {
    const path = new URL(response.url()).pathname;
    if (/glance[^/]*\.(js|css)$|\.woff2$/.test(path)) seen.set(path, response.status());
  });
  const errors = watchErrors(page);
  await openGlance(page);
  await page.evaluate(() => document.fonts.ready);

  const served = [...seen.entries()];
  expect(served.some(([path]) => /glance[^/]*\.js$/.test(path))).toBe(true);
  expect(served.some(([path]) => /glance[^/]*\.css$/.test(path))).toBe(true);
  // Redmine 6.1 and 7.0 lay plugin assets out differently; the font must be found on both
  expect(served.some(([path]) => path.endsWith('.woff2'))).toBe(true);
  expect(served.filter(([, status]) => status !== 200)).toEqual([]);
  expect(await page.evaluate(() => document.fonts.check('600 16px "Instrument Sans Variable"'))).toBe(true);
  expect(await page.evaluate(() => getComputedStyle(document.body).fontFamily)).toContain('Instrument Sans Variable');
  expect(errors).toEqual([]);
});

test('shell: a logged-out answer, or any HTML answer, sends the viewer to log in again', async ({ as }) => {
  // the session ends while the page is open: the next request is answered 401 (JSON)
  const expired = await as('teo');
  await openGlance(expired);
  await expired.context().clearCookies();
  await choose(expired, 'Period', 'Last 30 days');
  await expired.waitForURL(/\/login\?back_url=/);
  expect(decodeURIComponent(new URL(expired.url()).searchParams.get('back_url') ?? '')).toMatch(/\/glance\/\?days=30$/);

  // Redmine's own checks (an expired session, a forced password change) answer with a redirect to an HTML page,
  // which the browser follows: the app gets HTML where it expects JSON
  const redirected = await as('teo');
  await openGlance(redirected);
  await redirected.context().clearCookies();
  await redirected.route('**/glance/api/overview*', (route) => route.fulfill({ status: 200, contentType: 'text/html', body: '<html><body>Login</body></html>' }));
  await choose(redirected, 'Period', 'Last 30 days');
  await redirected.waitForURL(/\/login\?back_url=/);
});

test('shell: settings that are not ready say so, a failure offers a retry', async ({ as }) => {
  const page = await as('teo');
  await page.route('**/glance/api/overview*', (route) => route.fulfill({ status: 503, json: { error: 'not_configured' } }));
  await page.goto('/glance');
  await expect(page.getByRole('heading', { name: 'Glance is not set up yet' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Try again' })).toHaveCount(0);

  await page.unroute('**/glance/api/overview*');
  let failures = 1;
  await page.route('**/glance/api/overview*', (route) => (failures-- > 0 ? route.fulfill({ status: 500, json: { error: 'boom' } }) : route.continue()));
  await page.goto('/glance');
  await expect(page.getByRole('heading', { name: 'Glance could not load the numbers' })).toBeVisible();
  await page.getByRole('button', { name: 'Try again' }).click();
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Overview');
  await expect(page.getByTestId('stamp')).toBeVisible();

  // a project that is not in the tree or not open to the viewer is a 404: offer the whole tree
  await page.goto('/glance?project=nowhere');
  await expect(page.getByRole('heading', { name: 'That project is not available' })).toBeVisible();
  await page.getByRole('button', { name: 'Show all projects' }).click();
  await expect(page).not.toHaveURL(/project=/);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Overview');
});

test('shell: only an administrator sees the settings warnings', async ({ as }) => {
  const withWarnings = async (page: Awaited<ReturnType<typeof as>>) => {
    await page.route('**/glance/api/overview*', async (route) => {
      const response = await route.fetch();
      const body = await response.json();
      body.meta.warnings = ['status 99 (a bucket) no longer exists'];
      await route.fulfill({ response, json: body });
    });
  };

  const admin = await as('mira');
  await withWarnings(admin);
  await openGlance(admin);
  const banner = admin.getByRole('status', { name: 'Glance warnings' });
  await expect(banner).toContainText('status 99 (a bucket) no longer exists');

  // the server never sends warnings to anyone else; even if one did arrive, the page does not show it
  const dev = await as('teo');
  await withWarnings(dev);
  await openGlance(dev);
  await expect(dev.getByRole('status', { name: 'Glance warnings' })).toHaveCount(0);
});

test('shell: a viewer who can open nothing still gets the page', async ({ as }) => {
  const page = await as('zed');
  const errors = watchErrors(page);
  await openGlance(page);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Overview');
  await expect(page.getByRole('combobox', { name: 'Project' })).toBeVisible();
  await tab(page, 'Initiatives').click();
  await tab(page, 'Team').click();
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Team');
  expect(errors).toEqual([]);
});

test('shell: the tabs and filters work from the keyboard', async ({ as }) => {
  const page = await as('teo');
  await openGlance(page);
  await tab(page, 'Overview').focus();
  await page.keyboard.press('ArrowRight');
  await expect(tab(page, 'Initiatives')).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page).toHaveURL(/\/glance\/initiatives$/);

  await page.getByRole('combobox', { name: 'Period' }).focus();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('listbox')).toBeVisible();
  await page.keyboard.press('ArrowDown');
  await expect(page.getByRole('option', { name: 'Last 30 days' })).toHaveAttribute('data-highlighted', '');
  await page.keyboard.press('Enter');
  await expect(page).toHaveURL(/days=30/);
  await expect(page.getByRole('combobox', { name: 'Period' })).toBeFocused();
});

test('shell: a deep link to an initiative opens the Initiatives page', async ({ as }) => {
  const page = await as('teo');
  await openGlance(page, '/glance/initiatives/1');
  await expect(tab(page, 'Initiatives')).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Initiatives');
});

test('shell: the tab strip never scrolls up and down, on a laptop or a phone', async ({ as }) => {
  const page = await as('teo');
  for (const width of [1280, 375]) {
    await page.setViewportSize({ width, height: 800 });
    await openGlance(page);
    // the strip scrolls sideways on a phone; a pixel of the active tab's underline below it must not make it
    // scroll vertically too (a visible scrollbar where scroll bars are always shown)
    const strip = page.getByRole('tablist').locator('..');
    const [scroll, client, underline, bottom] = await strip.evaluate((el) => {
      const active = el.querySelector('[aria-selected="true"]') as HTMLElement;
      const after = getComputedStyle(active, '::after');
      const box = active.getBoundingClientRect();
      return [el.scrollHeight, el.clientHeight, box.bottom - parseFloat(after.bottom), el.getBoundingClientRect().bottom];
    });
    expect(scroll, `scroll height at ${width} px`).toBeLessThanOrEqual(client);
    expect(underline, `the underline stays inside the strip at ${width} px`).toBeLessThanOrEqual(bottom);
  }
});
