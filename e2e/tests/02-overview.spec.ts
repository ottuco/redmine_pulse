import { expect, type Locator, type Page } from '@playwright/test';
import { choose, openGlance, watchErrors } from '../helpers/glance';
import { test } from '../helpers/session';
import { OVERVIEW, ROLES } from '../helpers/seed';

// The Overview page on the demo company (test/e2e_seed.rb; the numbers are listed in helpers/seed.ts). teo is a
// developer who can open every project. The lists a number opens are Redmine's own issue lists.

const fmt = (n: number) => n.toLocaleString('en-US');
const stages = (page: Page) => page.locator('[data-stage]');
const stage = (page: Page, label: string) => page.locator(`[data-stage="${label}"]`);
const stageLink = (page: Page, label: string) => stage(page, label).getByTestId('stage-now');

async function openOverview(page: Page, path = '/glance') {
  await openGlance(page, path);
  await expect(page.getByTestId('pipeline')).toBeVisible();
  await expect(stage(page, 'New')).toBeVisible();
}

// Clicks a link that opens Redmine's issue list in a new tab; resolves to the list's total ("(1-7/7)" -> 7).
async function listTotal(page: Page, link: Locator): Promise<number> {
  const [popup] = await Promise.all([page.context().waitForEvent('page'), link.click()]);
  await popup.waitForLoadState('domcontentloaded');
  await expect(popup).toHaveURL(/\/issues\?/);
  const items = await popup.locator('#content .pagination .items').first().textContent();
  await popup.close();
  const match = /\/(\d+)\)/.exec(items ?? '');
  if (!match) throw new Error(`no total in "${items}"`);
  return Number(match[1]);
}

test('overview: the pipeline shows the seeded counts in order, In UAT tagged New where unused', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openOverview(page);

  const want = OVERVIEW.all7.pipeline;
  await expect(stages(page)).toHaveCount(want.length);
  for (const [label, now, moved] of want) {
    await expect(stage(page, label).getByTestId('stage-count')).toHaveText(fmt(now));
    if (label === 'Released') await expect(stage(page, label)).toContainText('released in the last 7 days');
    else if (label === 'New') await expect(stage(page, label)).toContainText('waiting to start');
    else await expect(stage(page, label).getByTestId('stage-moved')).toContainText(`+${fmt(moved ?? 0)} moved in`);
  }
  // the stages come in the settings' order, left to right
  const names = await stages(page).evaluateAll((els) =>
    els.map((el) => el.getAttribute('data-stage')));
  expect(names).toEqual(want.map(([label]) => label));
  // reopened tickets are shown inside In Progress
  await expect(stage(page, 'In Progress')).toContainText('3 reopened');
  // the waiting pile and the on-hold pile
  const side = page.getByTestId('pipeline-side');
  await expect(side).toContainText(`${OVERVIEW.all7.waiting} waiting on someone`);
  await expect(side).toContainText(`${OVERVIEW.all7.waitingStale} of them untouched for 30+ days`);
  await expect(side).toContainText(`${OVERVIEW.all7.hold} on hold`);
  // the settings mark In UAT as new to the team: it carries the tag, and says "not used yet" only while empty
  await expect(stage(page, 'In UAT').getByText('New', { exact: true })).toBeVisible();
  await expect(stage(page, 'In UAT')).not.toContainText('not used yet');

  // one project where nothing is in In UAT and nothing moved in
  await openOverview(page, '/glance?project=atlas-web');
  await expect(stage(page, 'In UAT').getByTestId('stage-count')).toHaveText('0');
  await expect(stage(page, 'In UAT').getByText('New', { exact: true })).toBeVisible();
  await expect(stage(page, 'In UAT')).toContainText('not used yet');
  // no other stage carries the tag
  await expect(stage(page, 'In QA').getByText('New', { exact: true })).toHaveCount(0);
  expect(errors).toEqual([]);
});

test('overview: the lede and the 30-day period', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);
  const lede = page.getByTestId('lede');
  await expect(lede).toContainText(`${OVERVIEW.all7.closed} tickets closed and ${OVERVIEW.all7.opened} opened in the last 7 days`);
  await expect(lede).toContainText('43 are being worked on');
  // "being worked on" opens the list of the working statuses
  expect(await listTotal(page, lede.getByRole('link', { name: '43' }))).toBe(43);
  await expect(lede).toContainText(`${OVERVIEW.all7.waiting} are waiting on someone`);

  await choose(page, 'Period', 'Last 30 days');
  await expect(lede).toContainText(`${OVERVIEW.all30.closed} tickets closed and ${fmt(OVERVIEW.all30.opened)} opened in the last 30 days`);
  await expect(stage(page, 'Released')).toContainText('released in the last 30 days');
  await expect(stage(page, 'Released').getByTestId('stage-count')).toHaveText(String(OVERVIEW.all30.released));
});

test('overview: the 1,234 stage fits without wrapping at 1280 px', async ({ as }) => {
  const page = await as('teo');
  await page.setViewportSize({ width: 1280, height: 900 });
  await openOverview(page);

  const count = stage(page, 'New').getByTestId('stage-count');
  await expect(count).toHaveText('1,234');
  const box = await count.boundingBox();
  const fontSize = await count.evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
  expect(box!.height).toBeLessThan(fontSize * 1.5);          // one line
  const column = await stage(page, 'New').boundingBox();
  expect(box!.x + box!.width).toBeLessThanOrEqual(column!.x + column!.width);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);

  // all seven stages are in one row
  const tops = await stages(page)
    .evaluateAll((els) => els.map((el) => Math.round(el.getBoundingClientRect().top)));
  expect(new Set(tops).size).toBe(1);
});

test('overview: a stage count opens the Redmine list with the same total in a new tab', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);

  const qa = stageLink(page, 'In QA');
  await expect(qa).toHaveAttribute('target', '_blank');
  expect(await listTotal(page, qa)).toBe(7);
  // the page itself did not navigate
  await expect(page).toHaveURL(/\/glance\/?$/);
  // the waiting pile, an exact number too
  expect(await listTotal(page, page.getByTestId('pipeline-side').getByRole('link', { name: String(OVERVIEW.all7.waiting) }))).toBe(OVERVIEW.all7.waiting);
  // "moved in" is approximate and says so
  // an approximate number's link keeps the attributes it is given (its root is a tooltip)
  const moved = stage(page, 'In QA').getByTestId('stage-moved-link');
  await expect(moved).toHaveAttribute('target', '_blank');
  await moved.focus();
  await expect(page.getByRole('tooltip')).toContainText('Approximate: Redmine has no exact filter for this');
});

test('overview: the four gauges show the seeded values', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);

  const g = OVERVIEW.all7.gauges;
  const pct = (a: number, b: number) => `${Math.round((a * 100) / b)}%`;
  await expect(page.getByRole('img', { name: `Closing pace: ${pct(g.closed, g.opened)}` })).toBeVisible();
  await expect(page.getByRole('img', { name: `Kept fresh: ${pct(g.fresh, g.open)}` })).toBeVisible();
  await expect(page.getByRole('img', { name: `Security started: ${pct(g.security_started, g.security_open)}` })).toBeVisible();
  await expect(page.getByRole('img', { name: `Initiatives on time: ${g.initiatives_on_time}/${g.initiatives_active}` })).toBeVisible();

  const gauges = page.getByTestId('gauges');
  await expect(gauges).toContainText(`${g.closed} closed for ${g.opened} opened`);
  await expect(gauges).toContainText(`${fmt(g.fresh)} of ${fmt(g.open)} open tickets changed in the last 30 days`);
  await expect(gauges).toContainText(`Security task: 6 of ${g.security_open} not started, ${g.security_new_urgent} of them urgent`);
  await expect(gauges).toContainText(`${g.initiatives_late} active initiatives are past their target date`);

  // the ring is drawn by the chart library (an arc for the track and one for the value)
  await expect(page.getByTestId('gauge-closing').locator('svg path').first()).toBeVisible();

  // a gauge's tooltip shows on keyboard focus
  const ring = page.getByRole('img', { name: /^Closing pace/ });
  await ring.focus();
  await expect(page.getByRole('tooltip')).toContainText('Closed ÷ opened, last 7 days. The tick marks 100%.');
});

test('overview: the initiatives gauge names the initiatives with no target date only when there are some', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);
  await expect(page.getByTestId('gauges')).not.toContainText('no target date');

  const other = await as('teo');
  await other.route('**/glance/api/overview*', async (route) => {
    const response = await route.fetch();
    const body = await response.json();
    body.gauges.initiatives_late = 1;
    body.gauges.initiatives_no_target = 2;
    await route.fulfill({ response, json: body });
  });
  await openOverview(other);
  await expect(other.getByTestId('gauges')).toContainText('1 active initiative is past its target date. 2 have no target date.');
});

test('overview: no Security gauge when no Security tracker is set up', async ({ as }) => {
  const page = await as('teo');
  await page.route('**/glance/api/overview*', async (route) => {
    const response = await route.fetch();
    const body = await response.json();
    body.security = null;
    await route.fulfill({ response, json: body });
  });
  await openOverview(page);
  await expect(page.getByRole('img', { name: /^Closing pace/ })).toBeVisible();
  await expect(page.getByRole('img', { name: /^Security started/ })).toHaveCount(0);
  await expect(page.getByTestId('security-note')).toHaveCount(0);
});

test('overview: at 1024 px every gauge ring fits its column', async ({ as }) => {
  const page = await as('teo');
  await page.setViewportSize({ width: 1024, height: 800 });
  await openOverview(page);
  const gauges = page.locator('[data-testid^="gauge-"]');
  await expect(gauges).toHaveCount(4);
  for (let i = 0; i < 4; i++) {
    const gauge = gauges.nth(i);
    const column = (await gauge.boundingBox())!;
    const ring = gauge.getByRole('img');
    const box = (await ring.boundingBox())!;
    expect(box.x + box.width, `gauge ${i} ring inside its column`).toBeLessThanOrEqual(column.x + column.width + 0.5);
    // nothing of the drawing is cut off by the ring's box
    const cut = await ring.evaluate((el) => {
      const r = el.getBoundingClientRect();
      return [...el.querySelectorAll('svg, svg path')].some((n) => {
        const b = n.getBoundingClientRect();
        return b.width > 0 && (b.right > r.right + 1 || b.left < r.left - 1);
      });
    });
    expect(cut, `gauge ${i} drawing cut`).toBe(false);
  }
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
});

test('overview: a zero denominator shows a dash, and a viewer who cannot open the Initiatives project has no such gauge', async ({ as }) => {
  const zed = await as('zed');
  await openOverview(zed);
  // zed can open nothing: every ratio has no denominator
  await expect(zed.getByRole('img', { name: 'Closing pace: –' })).toBeVisible();
  await expect(zed.getByRole('img', { name: 'Kept fresh: –' })).toBeVisible();
  await expect(zed.getByRole('img', { name: 'Security started: –' })).toBeVisible();
  await expect(zed.getByRole('img', { name: /^Initiatives on time/ })).toHaveCount(0);
  await expect(zed.getByTestId('pipeline')).toBeVisible();
  await expect(stage(zed, 'New').getByTestId('stage-count')).toHaveText('0');
  await expect(zed.getByTestId('trackers')).toContainText('No tickets');
});

test('overview: the weekly chart has a tooltip on hover of a week', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openOverview(page);

  const chart = page.getByTestId('trend');
  await expect(chart).toBeVisible();
  await chart.scrollIntoViewIfNeeded();
  await expect(chart.locator('svg').first()).toBeVisible();
  // 8 weeks of data: eight x positions to hover over
  const box = (await chart.locator('svg').first().boundingBox())!;
  await page.mouse.move(box.x + box.width * 0.45, box.y + box.height * 0.5, { steps: 4 });
  const tip = page.locator('.glance-tip');
  await expect(tip).toBeVisible();
  await expect(tip).toContainText('Week of');
  await expect(tip).toContainText(/Closed \d/);
  await expect(tip).toContainText(/opened \d/);

  await page.mouse.move(box.x + box.width * 0.2, box.y + box.height * 0.5, { steps: 4 });
  await expect(tip).toContainText('Week of');
  // the end labels of the two lines never touch, however close the last values are
  const closed = (await chart.getByText(/^Closed \d/).boundingBox())!;
  const opened = (await chart.getByText(/^Opened \d/).boundingBox())!;
  const apart = closed.x + closed.width <= opened.x || opened.x + opened.width <= closed.x ||
    closed.y + closed.height <= opened.y || opened.y + opened.height <= closed.y;
  expect(apart, `labels ${JSON.stringify(closed)} and ${JSON.stringify(opened)} overlap`).toBe(true);
  expect(errors).toEqual([]);
});

test('overview: close last values keep apart labels, and the y ticks are whole numbers', async ({ as }) => {
  const page = await as('teo');
  // last week: opened 1, closed 2; the others 0-2: a tiny scale where fractional ticks and touching labels would show
  await page.route('**/glance/api/overview*', async (route) => {
    const response = await route.fetch();
    const body = await response.json();
    body.weeks = body.weeks.map((w: { start: string }, i: number) => ({ ...w, opened: i % 3, closed: i === 7 ? 2 : 1, partial: i === 7 }));
    body.weeks[7].opened = 1;
    await route.fulfill({ response, json: body });
  });
  await openOverview(page);
  const chart = page.getByTestId('trend');
  await chart.scrollIntoViewIfNeeded();
  const ticks = await chart.locator('svg text').allTextContents();
  const yTicks = ticks.filter((t) => /^[\d.,]+$/.test(t));
  expect(yTicks.length).toBeGreaterThan(2);
  for (const t of yTicks) expect(t, 'whole-number tick').toMatch(/^\d+$/);
  const closed = (await chart.getByText(/^Closed \d/).boundingBox())!;
  const opened = (await chart.getByText(/^Opened \d/).boundingBox())!;
  expect(closed.y + closed.height <= opened.y || opened.y + opened.height <= closed.y ||
    closed.x + closed.width <= opened.x || opened.x + opened.width <= closed.x).toBe(true);
});

test('overview: trackers on one scale, the Security row note, and exact totals', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);

  const rows = page.getByTestId('trackers').getByTestId('bar-row');
  await expect(rows).toHaveCount(OVERVIEW.all7.trackers.length);
  for (const [i, [name, total]] of OVERVIEW.all7.trackers.entries()) {
    await expect(rows.nth(i)).toContainText(name);
    await expect(rows.nth(i).getByTestId('bar-total')).toHaveText(fmt(total));
  }

  // one shared scale: the widest row fills the track, a smaller row is its share of it
  const width = async (name: string) => {
    const row = rows.filter({ hasText: name });
    const w = await row.getByTestId('stack').evaluate((el) => el.getBoundingClientRect().width);
    return w;
  };
  const track = await rows.first().getByTestId('stack-track').evaluate((el) => el.getBoundingClientRect().width);
  expect(Math.abs((await width('Task')) - track)).toBeLessThan(2);
  expect(Math.abs((await width('Epic')) - (track * 93) / 427)).toBeLessThan(2);

  // the Security row note
  // (the Security task tracker is small here, so it is inside "Other 2 trackers": its facts stand under the rows)
  const s = OVERVIEW.all7.security;
  const note = page.getByTestId('security-note');
  await expect(note).toContainText('Security task');
  await expect(note).toContainText(`${s.never_started} never started`);
  await expect(note).toContainText(`${s.urgent} urgent`);
  await expect(note).toContainText('oldest open 4 months');
  await expect(note).toContainText(`${s.closed} closed in the last 7 days`);
  // its numbers open lists too
  expect(await listTotal(page, note.getByRole('link', { name: String(s.never_started) }))).toBe(s.never_started);

  // a row's tooltip lists every bucket with its count, and a total opens its list
  const task = rows.filter({ hasText: /^Task/ });
  await task.getByTestId('stack').focus();
  const tip = page.getByRole('tooltip');
  await expect(tip).toContainText('Being worked on');
  await expect(tip).toContainText('Waiting on someone');
  await expect(tip).toContainText('Not started');
  expect(await listTotal(page, task.getByTestId('bar-total').getByRole('link'))).toBe(427);
});

test('overview: By team rows show people and finished, and a row opens the Team page for that role', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);

  const rows = page.getByTestId('roles').getByTestId('bar-row');
  await expect(rows).toHaveCount(ROLES.length);
  for (const [i, [, label, people, open, finished]] of ROLES.entries()) {
    await expect(rows.nth(i)).toContainText(label);
    await expect(rows.nth(i)).toContainText(`${people} ${people === 1 ? 'person' : 'people'}, ${finished} finished`);
    await expect(rows.nth(i).getByTestId('bar-total')).toHaveText(fmt(open));
  }

  await rows.filter({ hasText: 'QA' }).getByRole('link', { name: /^QA/ }).click();
  await expect(page).toHaveURL(/\/glance\/team\?role=qa$/);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Team');

  // clicking the row's bar works the same way, and keeps the other filters
  await page.goto('/glance?days=30');
  await expect(page.getByTestId('roles')).toBeVisible();
  await page.getByTestId('roles').getByTestId('bar-row').filter({ hasText: 'PMs' }).getByTestId('stack').click();
  await expect(page).toHaveURL(/\/glance\/team\?days=30&role=pms$/);
});

test('overview: the legend names the bucket colours', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);
  await expect(page.getByTestId('bucket-legend').getByRole('listitem')).toHaveText([
    'Being worked on', 'Waiting on someone', 'Done, not released', 'Not started or on hold',
  ]);
});

test('overview: keyboard, Tab reaches each stage link and shows its tooltip', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);
  await page.getByRole('tab', { name: 'Team' }).focus();

  for (const [label, now, , ] of OVERVIEW.all7.pipeline) {
    // press Tab until the stage's link has the focus (the tabs, filters and "moved in" links come between)
    let reached = false;
    for (let i = 0; i < 12 && !reached; i++) {
      await page.keyboard.press('Tab');
      reached = await stageLink(page, label).evaluate((el) => el === document.activeElement);
    }
    expect(reached, `Tab reaches ${label}`).toBe(true);
    const text = label === 'Released' ? `${fmt(now)} released in the last 7 days` : `${fmt(now)} in ${label} now`;
    const tip = page.getByRole('tooltip').filter({ hasText: text });
    await expect(tip).toBeVisible();
    // Released counts moves, which Redmine cannot list exactly: its tooltip says so; the other stages are exact
    if (label === 'Released') await expect(tip).toContainText('Approximate: Redmine has no exact filter for this');
    else await expect(tip).not.toContainText('Approximate');
  }
});

test('overview: at 375 px the pipeline wraps to two columns and nothing scrolls sideways', async ({ as }) => {
  const page = await as('teo');
  await page.setViewportSize({ width: 375, height: 800 });
  const errors = watchErrors(page);
  await openOverview(page);
  await expect(page.getByTestId('trend')).toBeVisible();

  const lefts = await stages(page)
    .evaluateAll((els) => els.map((el) => Math.round(el.getBoundingClientRect().left)));
  expect(new Set(lefts).size).toBe(2);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
  await expect(stage(page, 'New').getByTestId('stage-count')).toHaveText('1,234');

  // the bar rows stay inside the screen too
  for (const id of ['trackers', 'roles', 'gauges', 'trend']) {
    const right = await page.getByTestId(id).evaluate((el) => el.getBoundingClientRect().right);
    expect(right, id).toBeLessThanOrEqual(375);
  }
  expect(errors).toEqual([]);
});

test('overview: the pipeline bars grow once on first load, and not with reduced motion', async ({ as }) => {
  const page = await as('teo');
  await openOverview(page);
  const bar = stage(page, 'In Progress').getByTestId('stage-bar');
  await expect(bar).toBeVisible();
  expect(await bar.evaluate((el) => getComputedStyle(el).animationName)).toBe('grow');

  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.reload();
  await expect(page.getByTestId('pipeline')).toBeVisible();
  expect(await stage(page, 'In Progress').getByTestId('stage-bar').evaluate((el) => getComputedStyle(el).animationName)).toBe('none');
});
