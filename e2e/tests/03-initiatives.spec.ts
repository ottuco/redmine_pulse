import { expect, type Locator, type Page } from '@playwright/test';
import { openGlance, tab, watchErrors } from '../helpers/glance';
import { test } from '../helpers/session';
import { INITIATIVES, INITIATIVE_FACTS, LONG_SUBJECT } from '../helpers/seed';

// The Initiatives page on the demo company (test/e2e_seed.rb; the initiatives are listed in helpers/seed.ts). teo is a
// developer who can open every project, zed can open nothing.

const LATE = 'rgb(184, 26, 36)'; // #B81A24
const group = (page: Page, name: string) => page.locator(`[data-group="${name}"]`);
const rows = (scope: Page | Locator) => scope.getByTestId('initiative-row');
const row = (page: Page, subject: string) => rows(page).filter({ has: page.getByRole('link', { name: subject, exact: true }) });
const panel = (page: Page) => page.getByRole('dialog');

async function openInitiatives(page: Page, path = '/glance/initiatives') {
  await openGlance(page, path);
  await expect(page.getByTestId('callout')).toBeVisible();
}

// The initiative's id, from its row's link ("/glance/initiatives/<id>").
async function idOf(page: Page, subject: string): Promise<string> {
  const href = (await row(page, subject).getByRole('link', { name: subject, exact: true }).getAttribute('href')) ?? '';
  const match = /\/initiatives\/(\d+)/.exec(href);
  if (!match) throw new Error(`no id in "${href}"`);
  return match[1];
}

test('initiatives: one table per status group in the settings order, with counts and rows by updates', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openInitiatives(page);

  await expect(tab(page, 'Initiatives')).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Initiatives');
  const names = Object.keys(INITIATIVES);
  await expect(page.locator('[data-group]')).toHaveCount(names.length);
  expect(await page.locator('[data-group]').evaluateAll((els) => els.map((el) => el.getAttribute('data-group')))).toEqual(names);

  for (const name of names) {
    const list = INITIATIVES[name];
    await expect(group(page, name).getByRole('heading', { level: 2 })).toContainText(name);
    await expect(group(page, name).getByTestId('group-count')).toHaveText(String(list.length));
    // rows come most updates first (7-day period)
    await expect(rows(group(page, name)).getByTestId('initiative-name')).toHaveText(list.map(([subject]) => subject));
    for (const [subject, , , , updates] of list) {
      await expect(row(page, subject).getByTestId('initiative-updates')).toHaveText(String(updates));
    }
  }
  // one wording for the period, never "this week"
  await expect(page.locator('th').filter({ hasText: 'Updates' }).first()).toHaveText('Updates, last 7 days');
  // the six columns share fixed widths in every table
  const widths = await page.locator('table').evaluateAll((tables) =>
    tables.map((t) => Array.from(t.querySelectorAll('col')).map((c) => (c as HTMLElement).style.width).join(' ')));
  expect(new Set(widths)).toEqual(new Set(['30% 17% 12% 10% 21% 10%']));
  expect(errors).toEqual([]);
});

test('initiatives: the callout states the two computed facts, the legend names the sub-ticket colours', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);
  const f = INITIATIVE_FACTS;
  const callout = page.getByTestId('callout');
  await expect(callout).toContainText(`${f.late_active} of ${f.active}`);
  await expect(callout).toContainText('active initiatives are past their target date');
  await expect(callout).toContainText(`${f.late_healthy} of those is still marked Healthy`);
  await expect(callout).toContainText(`${f.with_subs} of ${f.total}`);
  await expect(callout).toContainText('initiatives have sub-tickets');
  await expect(page.getByTestId('bucket-legend')).toContainText('Closed or released');
  await expect(page.getByTestId('bucket-legend')).toContainText('Not started or on hold');
});

test('initiatives: a 90-character subject is cut on one line and shows in full on hover', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);
  const name = row(page, LONG_SUBJECT).getByTestId('initiative-name');
  await expect(name).toHaveAttribute('title', LONG_SUBJECT);
  const cut = await name.evaluate((el) => ({ over: el.scrollWidth > el.clientWidth, overflow: getComputedStyle(el).textOverflow, ws: getComputedStyle(el).whiteSpace }));
  expect(cut).toEqual({ over: true, overflow: 'ellipsis', ws: 'nowrap' });
  // the row stays as high as one with a short name plus its second line
  const tall = (await row(page, LONG_SUBJECT).boundingBox())!.height;
  const short = (await row(page, 'Checkout redesign').boundingBox())!.height;
  expect(Math.abs(tall - short)).toBeLessThan(2);
});

test('initiatives: a late active initiative says how late in red, health has an icon and a label', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);

  // 45 days past its target, still marked Healthy: weeks
  const mobile = row(page, 'Mobile SDK refresh');
  const late = mobile.getByTestId('target-late');
  await expect(late).toHaveText('6 weeks late');
  await expect(late).toHaveCSS('color', LATE);
  await expect(mobile.getByTestId('initiative-health')).toHaveText('Healthy');
  await expect(mobile.getByTestId('initiative-health').locator('svg')).toBeVisible();
  // 100 days: months
  await expect(row(page, 'Checkout redesign').getByTestId('target-late')).toHaveText('3 months late');
  await expect(row(page, 'Checkout redesign').getByTestId('initiative-health')).toHaveText('At risk');
  await expect(row(page, 'Regional expansion').getByTestId('initiative-health')).toHaveText('Critical');
  // still ahead: "in N weeks", not red
  const ahead = row(page, 'Payments platform migration').getByTestId('target-ahead');
  await expect(ahead).toHaveText('in 4 weeks');
  await expect(ahead).not.toHaveCSS('color', LATE);
  await expect(row(page, LONG_SUBJECT).getByTestId('target-ahead')).toHaveText('in 3 months');
  // every open status gets the relative text: Live 20 days past, Blocked 5 days ahead, Planned 120 days ahead
  await expect(row(page, 'Unified status page').getByTestId('target-late')).toHaveText('3 weeks late');
  await expect(row(page, 'Regional expansion').getByTestId('target-ahead')).toHaveText('in 5 days');
  await expect(row(page, 'Partner portal').getByTestId('target-ahead')).toHaveText('in 4 months');
  // a closed status (Completed) shows its date only, however far past
  await expect(row(page, 'Legacy API retirement').getByTestId('initiative-target')).not.toContainText(/late|in \d/);
  await expect(row(page, 'Legacy API retirement').getByTestId('initiative-target')).toContainText(/\d+ [A-Z][a-z]{2}/);
  // no target and no health say so
  await expect(row(page, 'Self-serve onboarding').getByTestId('initiative-target')).toHaveText('No target');
  await expect(row(page, 'Self-serve onboarding').getByTestId('initiative-health')).toHaveText('Not set');
  await expect(row(page, 'Partner portal').getByTestId('initiative-health')).toHaveText('Not set');
  // stage with the next stage under it
  await expect(row(page, 'Mobile SDK refresh').getByTestId('initiative-stage')).toContainText('Build');
  await expect(row(page, 'Mobile SDK refresh').getByTestId('initiative-stage')).toContainText('next: Rollout');
});

test('initiatives: sub-tickets are a thin bar and the closed share; an initiative without any says so', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);

  const payments = row(page, 'Payments platform migration');
  await expect(payments.getByTestId('initiative-subs')).toContainText('17% closed of 6');
  const bar = payments.getByTestId('stack');
  await expect(bar).toHaveAttribute('aria-label', /Closed or released 1/);
  expect((await bar.boundingBox())!.height).toBe(8);
  await expect(row(page, 'Mobile SDK refresh').getByTestId('initiative-subs')).toContainText('0% closed of 4');
  // the row's tooltip lists every part
  await bar.hover();
  await expect(page.getByRole('tooltip')).toContainText('Closed or released');

  const none = row(page, 'Self-serve onboarding');
  await expect(none.getByTestId('initiative-subs')).toHaveText('No linked tickets');
  await expect(none.getByTestId('stack')).toHaveCount(0);
  await expect(none.getByTestId('initiative-updates')).toHaveText('0');
});

test('initiatives: an impact chip filters the rows on the page, All brings them back', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);

  const chips = page.getByTestId('impact-chips').getByRole('button');
  await expect(chips).toHaveText(['All', 'High', 'Low', 'Medium']);
  await expect(chips.first()).toHaveAttribute('aria-pressed', 'true');
  const total = Object.values(INITIATIVES).flat().length;
  await expect(rows(page)).toHaveCount(total);

  await page.getByTestId('impact-chips').getByRole('button', { name: 'Low', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Low', exact: true })).toHaveAttribute('aria-pressed', 'true');
  await expect(rows(page).getByTestId('initiative-name')).toHaveText([LONG_SUBJECT, 'Legacy API retirement']);
  // groups with nothing left are not shown; the others count what is left
  await expect(page.locator('[data-group]')).toHaveCount(2);
  await expect(group(page, 'Active').getByTestId('group-count')).toHaveText('1');
  await expect(page).toHaveURL(/\/glance\/initiatives$/);

  await chips.first().click();
  await expect(rows(page)).toHaveCount(total);
  await expect(page.locator('[data-group]')).toHaveCount(Object.keys(INITIATIVES).length);
});

test('initiatives: a row opens the side panel, Escape closes it and restores the address and the focus', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openInitiatives(page, '/glance/initiatives?days=30');
  await expect(page.locator('th').filter({ hasText: 'Updates' }).first()).toHaveText('Updates, last 30 days');
  const id = await idOf(page, 'Mobile SDK refresh');

  // a click on the row (not on its link) opens the panel
  await row(page, 'Mobile SDK refresh').getByTestId('initiative-updates').click();
  await expect(page).toHaveURL(new RegExp(`/glance/initiatives/${id}\\?days=30$`));
  const dialog = panel(page);
  await expect(dialog).toBeVisible();
  // it slides in from the right edge; once settled it is 460 px wide and touches the edge
  await expect.poll(async () => {
    const box = (await dialog.boundingBox())!;
    return [Math.round(box.width), Math.round(box.x + box.width)];
  }).toEqual([460, page.viewportSize()!.width]);
  // focus is inside the panel
  expect(await dialog.evaluate((el) => el.contains(document.activeElement))).toBe(true);

  await expect(dialog.getByRole('heading', { name: 'Mobile SDK refresh' })).toBeVisible();
  const details = dialog.getByTestId('panel-details');
  await expect(details).toContainText('Kai Moreau');                 // owner
  await expect(details).toContainText('Active');                     // status
  await expect(details).toContainText('Build, next Rollout');        // stage
  await expect(details).toContainText('6 weeks late');
  await expect(details).toContainText('Healthy');
  await expect(details).toContainText('Medium');                     // business impact
  await expect(details).toContainText('Last 30 days');
  await expect(details).toContainText('8 updates');                  // 30-day period
  await expect(dialog.getByTestId('panel-subs')).toContainText('4');
  await expect(dialog.getByTestId('panel-projects')).toContainText('Atlas API');
  await expect(dialog.getByTestId('panel-projects')).toContainText('Atlas Web');
  // the bar of sub-tickets with the count inside the wide parts
  await expect(dialog.getByTestId('stack')).toBeVisible();

  await page.keyboard.press('Escape');
  await expect(dialog).toHaveCount(0);
  await expect(page).toHaveURL(/\/glance\/initiatives\?days=30$/);
  // focus goes back to the row it came from
  await expect(row(page, 'Mobile SDK refresh').getByRole('link', { name: 'Mobile SDK refresh' })).toBeFocused();
  expect(errors).toEqual([]);
});

test('initiatives: the scrim closes the panel, the keyboard opens a row, the panel links to the initiative in Redmine', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);
  const id = await idOf(page, 'Fraud rules engine');

  // keyboard: focus the row's link, Enter
  await row(page, 'Fraud rules engine').getByRole('link', { name: 'Fraud rules engine' }).focus();
  await page.keyboard.press('Enter');
  await expect(page).toHaveURL(new RegExp(`/glance/initiatives/${id}$`));
  await expect(panel(page)).toBeVisible();
  await expect(panel(page).getByTestId('panel-details')).toContainText('Last 7 days');

  // the panel's link opens the initiative itself, in a new tab
  const link = panel(page).getByRole('link', { name: `#${id} in Redmine` });
  await expect(link).toHaveAttribute('target', '_blank');
  const [popup] = await Promise.all([page.context().waitForEvent('page'), link.click()]);
  await popup.waitForLoadState('domcontentloaded');
  await expect(popup).toHaveURL(new RegExp(`/issues/${id}$`));
  await expect(popup.locator('#content')).toContainText('Fraud rules engine');
  await popup.close();

  // a click outside the panel closes it
  await page.mouse.click(40, 300);
  await expect(panel(page)).toHaveCount(0);
  await expect(page).toHaveURL(/\/glance\/initiatives$/);
});

test('initiatives: an address with an id opens the panel on load; an unknown id shows no panel and leaves the address', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);
  const id = await idOf(page, 'Partner portal');

  await openGlance(page, `/glance/initiatives/${id}`);
  await expect(panel(page)).toBeVisible();
  await expect(panel(page).getByRole('heading', { name: 'Partner portal' })).toBeVisible();
  // no sub-tickets under this one? it has two, both not started
  await expect(panel(page).getByTestId('panel-subs')).toContainText('2');

  await openGlance(page, '/glance/initiatives/999999999');
  await expect(page.getByTestId('callout')).toBeVisible();
  await expect(panel(page)).toHaveCount(0);
  await expect(page).toHaveURL(/\/glance\/initiatives$/);

  // the panel of an initiative without sub-tickets says so
  await openInitiatives(page);
  const empty = await idOf(page, 'Self-serve onboarding');
  await openGlance(page, `/glance/initiatives/${empty}`);
  await expect(panel(page)).toContainText('No tickets are linked under this initiative yet');
});

test('initiatives: closing the panel replaces its history entry, so Back leaves the page instead of reopening it', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);
  await page.getByRole('tab', { name: 'Overview' }).click();
  await expect(page).toHaveURL(/\/glance\/$/);
  await tab(page, 'Initiatives').click();
  await row(page, 'Mobile SDK refresh').getByTestId('initiative-updates').click();
  await expect(panel(page)).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(panel(page)).toHaveCount(0);
  await page.goBack();                                  // the entry before the panel: the list as it was
  await expect(page).toHaveURL(/\/glance\/initiatives$/);
  await expect(panel(page)).toHaveCount(0);
  await page.goBack();
  await expect(page).toHaveURL(/\/glance\/$/);
});

test('initiatives: the focus ring of a row link is not clipped by any container', async ({ as }) => {
  const page = await as('teo');
  await openInitiatives(page);
  const link = row(page, 'Mobile SDK refresh').getByRole('link', { name: 'Mobile SDK refresh' });
  await link.focus();
  await page.keyboard.press('Shift+Tab');
  await page.keyboard.press('Tab');
  await expect(link).toBeFocused();
  // the outline (2 px, 2 px away) draws outside the link: no ancestor up to <main> may cut it off
  const clipping = await link.evaluate((el) => {
    const found: string[] = [];
    for (let node = el.parentElement; node && node.tagName !== 'MAIN'; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (style.overflowX !== 'visible' || style.overflowY !== 'visible') found.push(node.tagName);
    }
    return found;
  });
  expect(clipping).toEqual([]);
  expect(await link.evaluate((el) => getComputedStyle(el).outlineStyle)).not.toBe('none');
});

test('initiatives: with no active initiative the callout shows a dash, not "0 of 0"', async ({ as }) => {
  const page = await as('teo');
  // the page's own data with the active count taken away (no seeded viewer sees a company without active initiatives)
  await page.route('**/glance/api/initiatives**', async (route) => {
    const response = await route.fetch();
    const body = await response.json();
    body.facts = { ...body.facts, active: 0, late_active: 0, late_healthy: 0 };
    await route.fulfill({ response, json: body });
  });
  await openInitiatives(page);
  const callout = page.getByTestId('callout');
  await expect(callout).toContainText('No initiative is active right now.');
  await expect(callout).not.toContainText('0 of 0');
  await expect(callout.locator('.num').first()).toHaveText('–');
});

test('initiatives: a viewer who can open nothing gets the message, no tables, no panel, and no initiatives gauge on Overview', async ({ as }) => {
  const zed = await as('zed');
  const errors = watchErrors(zed);
  await openGlance(zed, '/glance/initiatives');
  await expect(zed.getByText("You can't open the Initiatives project in Redmine.")).toBeVisible();
  await expect(zed.locator('table')).toHaveCount(0);
  await expect(zed.getByTestId('callout')).toHaveCount(0);

  // an id in the address is dropped too
  await openGlance(zed, '/glance/initiatives/1');
  await expect(zed.getByText("You can't open the Initiatives project in Redmine.")).toBeVisible();
  await expect(panel(zed)).toHaveCount(0);
  await expect(zed).toHaveURL(/\/glance\/initiatives$/);

  await tab(zed, 'Overview').click();
  await expect(zed.getByTestId('pipeline')).toBeVisible();
  await expect(zed.getByRole('img', { name: /^Initiatives on time/ })).toHaveCount(0);
  expect(errors).toEqual([]);
});

test('initiatives: at 375 px the secondary columns are dropped; Target and Health stay on screen, nothing scrolls sideways', async ({ as }) => {
  const page = await as('teo');
  await page.setViewportSize({ width: 375, height: 800 });
  await openInitiatives(page);
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow).toBeLessThanOrEqual(0);

  const first = group(page, 'Active');
  for (const hidden of ['Stage', 'Sub-tickets', 'Updates, last 7 days']) {
    await expect(first.getByRole('columnheader', { name: hidden })).toBeHidden();
  }
  await expect(first.getByTestId('initiative-stage').first()).toBeHidden();
  await expect(first.getByTestId('initiative-subs').first()).toBeHidden();
  await expect(first.getByTestId('initiative-updates').first()).toBeHidden();
  for (const shown of ['Initiative', 'Target', 'Health']) {
    const head = first.getByRole('columnheader', { name: shown });
    await expect(head).toBeVisible();
    const box = (await head.boundingBox())!;
    expect(box.x).toBeGreaterThanOrEqual(0);
    expect(box.x + box.width).toBeLessThanOrEqual(375);
  }
  // the late text and the health label of a row fit inside their cells
  const late = row(page, 'Mobile SDK refresh').getByTestId('target-late');
  await expect(late).toBeVisible();
  const health = row(page, 'Mobile SDK refresh').getByTestId('initiative-health');
  const box = (await health.boundingBox())!;
  expect(box.x + box.width).toBeLessThanOrEqual(375);
  // the panel fits the screen
  await row(page, 'Mobile SDK refresh').getByRole('link', { name: 'Mobile SDK refresh' }).click();
  const panelBox = (await panel(page).boundingBox())!;
  expect(Math.round(panelBox.width)).toBeLessThanOrEqual(375);
});
