import { expect, type Locator, type Page } from '@playwright/test';
import { openGlance, watchErrors } from '../helpers/glance';
import { test } from '../helpers/session';
import { PEOPLE, ROLES, UNMAPPED } from '../helpers/seed';

// The Team page on the demo company (test/e2e_seed.rb; the people are listed in helpers/seed.ts). teo is a developer
// who can open every project. The lists a number opens are Redmine's own issue lists.

const fmt = (n: number) => n.toLocaleString('en-US');
const rows = (page: Page) => page.getByTestId('person-row');
const row = (page: Page, name: string) => page.locator(`[data-person="${name}"]`);
const roleItem = (page: Page, label: string) => page.getByTestId('role-filter').getByRole('button', { name: new RegExp(`^${label}\\b`) });
const total = (page: Page, key: 'working' | 'waiting' | 'finished' | 'stale') => page.locator(`[data-total="${key}"]`);
const totalNum = (page: Page, key: 'working' | 'waiting' | 'finished' | 'stale') => total(page, key).locator('dd');
const totalLabel = (page: Page, key: 'working' | 'waiting' | 'finished' | 'stale') => total(page, key).locator('dt');
// A role's people from the seed (everyone of a seeded role holds 3 or more tickets, so the table lists them all):
// [working, waiting, finished 7 days, finished 30 days, untouched] summed over the role (every role when `key` is null).
const roleSum = (key: string | null) => {
  const mine = PEOPLE.filter(([, role]) => key === null || role === key);
  const add = (i: number) => mine.reduce((sum, person) => sum + (person[i] as number), 0);
  return { working: add(2), waiting: add(3), finished7: add(4), finished30: add(5), stale: add(6) };
};
const label = (key: string) => ROLES.find(([k]) => k === key)![1];

async function openTeam(page: Page, path = '/glance/team') {
  await openGlance(page, path);
  await expect(page.getByTestId('people-table')).toBeVisible();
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

// The team payload as the app got it, for the sums the page must show.
async function teamPayload(page: Page, days = 7) {
  const response = await page.request.get(`/glance/api/team?days=${days}`);
  return (await response.json()) as { roles: { key: string; counts: Record<string, number>; finished: number; stale_30d: number }[] };
}

test('team: Everyone lists the seeded people with 3 or more open tickets, most worked on first, teo marked You', async ({ as }) => {
  const page = await as('teo');
  const errors = watchErrors(page);
  await openTeam(page);

  await expect(page.getByRole('tab', { name: 'Team' })).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Team');
  await expect(page.getByTestId('role-lede')).toHaveText('9 people have 3 or more open tickets, sorted by what they are working on now.');
  await expect(rows(page).getByTestId('person-name')).toHaveText(PEOPLE.map(([name]) => name));
  for (const [name, role, working, waiting, finished7, , stale] of PEOPLE) {
    const r = row(page, name);
    await expect(r).toContainText(label(role));
    await expect(r.getByTestId('person-working')).toHaveText(fmt(working));
    await expect(r.getByTestId('person-waiting')).toHaveText(fmt(waiting));
    await expect(r.getByTestId('person-finished')).toHaveText(fmt(finished7));
    await expect(r.getByTestId('person-stale')).toHaveText(fmt(stale));
  }
  // Zed and the other people with fewer than 3 open tickets are not listed
  await expect(page.getByTestId('people-table').getByText('Zed Quill')).toHaveCount(0);

  // the viewer's own row is marked, nobody else's
  await expect(page.getByTestId('you')).toHaveCount(1);
  await expect(row(page, 'Teo Marin').getByTestId('you')).toHaveText('You');
  expect(errors).toEqual([]);
});

test('team: the viewer is the one marked You', async ({ as }) => {
  const page = await as('rafa');
  await openTeam(page);
  await expect(page.getByTestId('you')).toHaveCount(1);
  await expect(row(page, 'Rafa Okoye').getByTestId('you')).toHaveText('You');
});

test('team: the filter has Everyone, then the roles in order, each with its people count', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  const everyone = ROLES.reduce((sum, [, , people]) => sum + people, 0);
  const want = [`Everyone ${everyone}`, ...ROLES.map(([, name, people]) => `${name} ${people}`)];
  const items = page.getByTestId('role-filter').getByRole('button');
  await expect(items).toHaveCount(want.length);
  expect((await items.allTextContents()).map((text) => text.replace(/\s+/g, ' ').trim())).toEqual(want);
  await expect(roleItem(page, 'Everyone')).toHaveAttribute('aria-pressed', 'true');
});

test('team: choosing CSD shows only rafa and the address says ?role=csd, a reload keeps it, Everyone clears it', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);

  await roleItem(page, 'CSD').click();
  await expect(page).toHaveURL(/\/glance\/team\?role=csd$/);
  await expect(rows(page)).toHaveCount(1);
  await expect(rows(page).first()).toContainText('Rafa Okoye');
  await expect(roleItem(page, 'CSD')).toHaveAttribute('aria-pressed', 'true');
  await expect(page.getByTestId('role-lede')).toContainText('CSD');

  await page.reload();
  await expect(page.getByTestId('people-table')).toBeVisible();
  await expect(roleItem(page, 'CSD')).toHaveAttribute('aria-pressed', 'true');
  await expect(rows(page)).toHaveCount(1);

  // the selection follows the tabs
  await page.getByRole('tab', { name: 'Overview' }).click();
  await expect(page).toHaveURL(/\/glance\/\?role=csd$/);
  await page.getByRole('tab', { name: 'Team' }).click();
  await expect(roleItem(page, 'CSD')).toHaveAttribute('aria-pressed', 'true');

  // clicking the chosen role again keeps it; Everyone clears it
  await roleItem(page, 'CSD').click();
  await expect(roleItem(page, 'CSD')).toHaveAttribute('aria-pressed', 'true');
  await roleItem(page, 'Everyone').click();
  await expect(page).toHaveURL(/\/glance\/team$/);
  await expect(rows(page)).toHaveCount(PEOPLE.length);
});

test('team: an unknown role in the address falls back to Everyone and leaves the address', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page, '/glance/team?days=30&role=nope');
  await expect(roleItem(page, 'Everyone')).toHaveAttribute('aria-pressed', 'true');
  await expect(rows(page)).toHaveCount(PEOPLE.length);
  await expect(page).toHaveURL(/\/glance\/team\?days=30$/);
});

test('team: the four totals follow the selection (exact figures from the seed)', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);

  // Everyone: 43 being worked on, 18 waiting, 33 finished, 10 untouched (7 days)
  const everyone = roleSum(null);
  expect(everyone).toMatchObject({ working: 43, waiting: 18, finished7: 33, finished30: 44, stale: 10 });
  await expect(totalNum(page, 'working')).toHaveText('43');
  await expect(totalNum(page, 'waiting')).toHaveText('18');
  await expect(totalNum(page, 'finished')).toHaveText('33');
  await expect(totalNum(page, 'stale')).toHaveText('10');
  await expect(totalLabel(page, 'working')).toHaveText('Being worked on');
  await expect(totalLabel(page, 'waiting')).toHaveText('Waiting on someone');
  await expect(totalLabel(page, 'finished')).toHaveText('Finished, last 7 days');
  await expect(totalLabel(page, 'stale')).toHaveText('Untouched 30+ days');

  // every role, from its people and the seeded role rows
  for (const [key, name, , , finished, untouched] of ROLES) {
    await roleItem(page, name).click();
    const sums = roleSum(key);
    await expect(totalNum(page, 'working')).toHaveText(String(sums.working));
    await expect(totalNum(page, 'waiting')).toHaveText(String(sums.waiting));
    await expect(totalNum(page, 'finished')).toHaveText(String(finished));
    await expect(totalNum(page, 'stale')).toHaveText(String(untouched));
    expect(sums.finished7).toBe(finished);
    expect(sums.stale).toBe(untouched);
  }

  // 30 days: the label, the column and the figures change, never "this week"
  await page.goto('/glance/team?days=30&role=devs');
  await expect(totalLabel(page, 'finished')).toHaveText('Finished, last 30 days');
  await expect(totalNum(page, 'finished')).toHaveText('30');
  await expect(page.getByRole('columnheader', { name: 'Finished, last 30 days' })).toBeVisible();
  await roleItem(page, 'Everyone').click();
  await expect(totalNum(page, 'finished')).toHaveText('44');
  await expect(page.getByText(/this week/i)).toHaveCount(0);
});

test('team: the totals are links to Redmine lists; the exact ones match, Finished says it is approximate', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  const link = (key: 'working' | 'waiting' | 'finished' | 'stale') => totalNum(page, key).getByRole('link');

  expect(await listTotal(page, link('working'))).toBe(43);
  expect(await listTotal(page, link('waiting'))).toBe(18);
  expect(await listTotal(page, link('stale'))).toBe(10);
  await expect(link('finished')).toHaveAttribute('target', '_blank');
  await link('finished').focus();
  await expect(page.getByRole('tooltip').filter({ hasText: 'Approximate' })).toBeVisible();
  await link('working').focus();
  await expect(page.getByRole('tooltip').filter({ hasText: 'Approximate' })).toHaveCount(0);

  await roleItem(page, 'Developers').click();
  expect(await listTotal(page, link('working'))).toBe(30);
  expect(await listTotal(page, link('waiting'))).toBe(3);
  expect(await listTotal(page, link('stale'))).toBe(2);
});

test('team: Finished for teo is the seeded credit (Done while assigned to him, then released by mira)', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  const finished = row(page, 'Teo Marin').getByTestId('person-finished');
  await expect(finished).toHaveText('6');
  // 30 days: kai's Done-then-released ticket and teo's own add up to 9
  await page.goto('/glance/team?days=30');
  await expect(row(page, 'Teo Marin').getByTestId('person-finished')).toHaveText('9');
  // and Mira (who released both) is credited only the ticket she released without an earlier Done move
  await expect(row(page, 'Mira Lund').getByTestId('person-finished')).toHaveText('3');
});

test('team: every count opens the Redmine list behind it; the exact ones match the numbers, Finished says it is approximate', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  const teo = row(page, 'Teo Marin');

  expect(await listTotal(page, teo.getByTestId('person-working').getByRole('link'))).toBe(12);
  expect(await listTotal(page, teo.getByTestId('person-waiting').getByRole('link'))).toBe(1);
  expect(await listTotal(page, teo.getByTestId('person-stale').getByRole('link'))).toBe(2);
  expect(await listTotal(page, row(page, 'Noor Haddad').getByTestId('person-stale').getByRole('link'))).toBe(4);

  // Finished is "nearest list": it opens a Redmine list and its tooltip says it is approximate
  const finished = teo.getByTestId('person-finished').getByRole('link');
  await expect(finished).toHaveAttribute('target', '_blank');
  await finished.focus();
  await expect(page.getByRole('tooltip').filter({ hasText: 'Approximate' })).toBeVisible();
  await expect(teo.getByTestId('person-working').getByRole('link')).toHaveAttribute('target', '_blank');
  await teo.getByTestId('person-working').getByRole('link').focus();
  await expect(page.getByRole('tooltip').filter({ hasText: 'Approximate' })).toHaveCount(0);
});

test('team: the stacked bars share one scale (the biggest person in the selection fills the track)', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  const widths = async () =>
    rows(page).evaluateAll((trs) =>
      trs.map((tr) => {
        const bar = tr.querySelector<HTMLElement>('[data-testid="stack"]')!;
        const track = tr.querySelector<HTMLElement>('[data-testid="stack-track"]')!;
        return bar.getBoundingClientRect().width / track.getBoundingClientRect().width;
      }),
    );
  const everyone = await widths();
  // the biggest person fills the track, a person with 3 tickets is a stub
  expect(Math.max(...everyone)).toBeGreaterThan(0.98);
  expect(everyone[everyone.length - 1]).toBeLessThan(0.5);

  // alone in CSD, rafa is the biggest: the scale is the selection's
  await roleItem(page, 'CSD').click();
  await expect(rows(page)).toHaveCount(1);
  expect((await widths())[0]).toBeGreaterThan(0.98);

  // a bar names its parts for screen readers and in its tooltip
  const bar = rows(page).first().getByTestId('stack');
  await expect(bar).toHaveAttribute('aria-label', /Rafa Okoye: .*Being worked on 1.*Waiting on someone 6/);
  await bar.focus();
  await expect(page.getByRole('tooltip').filter({ hasText: 'Waiting on someone' })).toBeVisible();
});

test('team: the note about people in no role group shows under Everyone and Other only', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  const note = page.getByTestId('unmapped-note');
  await expect(note).toBeVisible();
  await expect(note).toContainText(`${UNMAPPED} person with open tickets is in no role group in Redmine`);
  await expect(note).not.toContainText('Orbit');

  await roleItem(page, 'Other').click();
  await expect(note).toBeVisible();
  await expect(rows(page)).toHaveCount(1);
  await expect(rows(page).first()).toContainText('Sol Varga');

  await roleItem(page, 'QA').click();
  await expect(note).toBeHidden();
  await roleItem(page, 'Everyone').click();
  await expect(note).toBeVisible();

  // nobody unmapped: no note (the payload's own data with the count set to 0)
  await page.route('**/glance/api/team**', async (route) => {
    const response = await route.fetch();
    const body = await response.json();
    body.unmapped = 0;
    await route.fulfill({ response, json: body });
  });
  await page.reload();
  await expect(page.getByTestId('people-table')).toBeVisible();
  await expect(page.getByTestId('unmapped-note')).toHaveCount(0);
});

test('team: a role nobody holds tickets in says so, and a viewer who can open nothing gets an empty page', async ({ as }) => {
  const page = await as('zed');
  await openGlance(page, '/glance/team');
  await expect(rows(page)).toHaveCount(0);
  await expect(page.getByTestId('people-empty')).toBeVisible();
  await expect(totalNum(page, 'working')).toHaveText('0');
  await expect(totalNum(page, 'finished')).toHaveText('0');
  await expect(page.getByTestId('people-empty')).toHaveText('No one has 3 or more open tickets right now.');
  await expect(page.getByTestId('role-filter').getByRole('button')).toHaveCount(ROLES.length + 1);
});

test('team: keyboard, the filter is one tab stop, arrows move and Enter chooses, the focus ring is not clipped', async ({ as }) => {
  const page = await as('teo');
  await openTeam(page);
  await roleItem(page, 'Everyone').focus();
  await page.keyboard.press('ArrowRight');
  await expect(roleItem(page, 'Developers')).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page).toHaveURL(/\/glance\/team\?role=devs$/);
  await expect(rows(page)).toHaveCount(3);
  // no ancestor up to <main> may cut off the ring of the focused item
  const clipping = await roleItem(page, 'Developers').evaluate((el) => {
    const found: string[] = [];
    for (let node = el.parentElement; node && node.tagName !== 'MAIN'; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (style.overflowX !== 'visible' || style.overflowY !== 'visible') found.push(node.tagName);
    }
    return found;
  });
  expect(clipping).toEqual([]);
  // the ring is a box-shadow (the shadcn item has no outline): 2 px when the keyboard focus is on the item, also on
  // the chosen one (whose resting ring is 1 px)
  const shadow = (label: string) => roleItem(page, label).evaluate((el) => getComputedStyle(el).boxShadow);
  const chosen = roleItem(page, 'Developers');
  await expect(chosen).toBeFocused();
  // (the item eases between its looks, so each reading polls until it settles)
  await expect.poll(() => shadow('Developers')).toMatch(/0px 0px 0px 2px/);
  await chosen.evaluate((el) => (el as HTMLElement).blur());
  await expect.poll(() => shadow('Developers')).toMatch(/0px 0px 0px 1px/);
  expect(await shadow('Developers')).not.toMatch(/0px 0px 0px 2px/);
  // a not chosen item: no ring at rest, 2 px with the keyboard on it
  expect(await shadow('QA')).not.toMatch(/0px 0px 0px [12]px/);
  await chosen.focus();
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('ArrowRight');
  await expect(roleItem(page, 'QA')).toBeFocused();
  await expect.poll(() => shadow('QA')).toMatch(/0px 0px 0px 2px/);
});

test('team: at 375 px the bar, Finished and Untouched are dropped; Person, being worked on and waiting stay, nothing scrolls sideways', async ({ as }) => {
  const page = await as('teo');
  await page.setViewportSize({ width: 375, height: 800 });
  await openTeam(page);
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow).toBeLessThanOrEqual(0);

  const table = page.getByTestId('people-table');
  for (const hidden of ['Open tickets', 'Finished, last 7 days', 'Untouched 30+ days']) {
    await expect(table.getByRole('columnheader', { name: hidden })).toBeHidden();
  }
  const teo = row(page, 'Teo Marin');
  await expect(teo.getByTestId('stack-track')).toBeHidden();
  await expect(teo.getByTestId('person-finished')).toBeHidden();
  await expect(teo.getByTestId('person-stale')).toBeHidden();
  for (const shown of ['Person', 'Being worked on', 'Waiting']) {
    const head = table.getByRole('columnheader', { name: shown });
    await expect(head).toBeVisible();
    const box = (await head.boundingBox())!;
    expect(box.x).toBeGreaterThanOrEqual(0);
    expect(box.x + box.width).toBeLessThanOrEqual(375);
  }
  await expect(teo.getByTestId('you')).toBeVisible();
  // the filter wraps instead of scrolling the page
  const last = (await roleItem(page, 'Other').boundingBox())!;
  expect(last.x + last.width).toBeLessThanOrEqual(375);
});
