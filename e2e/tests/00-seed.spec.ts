import { expect, type Page } from '@playwright/test';
import { INITIATIVE_FACTS, INITIATIVES, LONG_SUBJECT, OVERVIEW, PEOPLE, ROLES, UNMAPPED } from '../helpers/seed';
import { test } from '../helpers/session';

// The demo data is what the page specs count on: these checks fail first when test/e2e_seed.rb and
// helpers/seed.ts drift apart.

async function data(page: Page, path: string) {
  const response = await page.request.get(`/glance/api/${path}`);
  expect(response.status()).toBe(200);
  return response.json();
}

test('seed: the overview numbers', async ({ as }) => {
  const mira = await as('mira');
  const o = await data(mira, 'overview?days=7');
  const want = OVERVIEW.all7;
  expect(o.pipeline.map((s: any) => [s.label, s.now.n, s.moved_in?.n ?? null, s.reopened])).toEqual(want.pipeline);
  expect([o.waiting.n, o.waiting_stale.n, o.hold.n, o.opened.n, o.closed.n]).toEqual([want.waiting, want.waitingStale, want.hold, want.opened, want.closed]);
  expect(o.gauges).toEqual(want.gauges);
  expect(o.trackers.map((t: any) => [t.name, t.total.n])).toEqual(want.trackers);
  expect({ open: o.security.open.n, never_started: o.security.never_started.n, urgent: o.security.urgent.n,
           oldest_days: o.security.oldest_days, closed: o.security.closed }).toEqual(want.security);
  expect(o.roles.map((r: any) => [r.key, r.label, r.people, r.total.n, r.finished.n, r.stale_30d.n])).toEqual(ROLES);

  const thirty = await data(mira, 'overview?days=30');
  expect(thirty.pipeline[5].moved_in.n).toBe(OVERVIEW.all30.done[1]);
  expect(thirty.pipeline[6].now.n).toBe(OVERVIEW.all30.released);
  expect([thirty.opened.n, thirty.closed.n]).toEqual([OVERVIEW.all30.opened, OVERVIEW.all30.closed]);

  for (const [project, want7] of [['atlas-api', OVERVIEW.api7], ['atlas-web', OVERVIEW.web7]] as const) {
    const part = await data(mira, `overview?days=7&project=${project}`);
    expect(part.pipeline.map((s: any) => [s.label, s.now.n, s.moved_in?.n ?? null, s.reopened])).toEqual(want7.pipeline);
    expect([part.waiting.n, part.opened.n, part.closed.n]).toEqual([want7.waiting, want7.opened, want7.closed]);
  }
});

test('seed: team, the same for every viewer', async ({ as }) => {
  const team = await data(await as('ines'), 'team?days=7');
  expect(team.people.map((p: any) => [p.name, p.role, p.working.n, p.waiting.n, p.finished.n, p.stale_30d.n]))
    .toEqual(PEOPLE.map(([name, role, working, waiting, finished, , stale]) => [name, role, working, waiting, finished, stale]));
  expect(team.people.filter((p: any) => p.me).map((p: any) => p.name)).toEqual(['Ines Duarte']);
  expect(team.unmapped).toBe(UNMAPPED);
  // Everyone: 43 being worked on, 18 waiting, 33 finished, 10 untouched
  expect(['working', 'waiting', 'finished', 'stale_30d'].map((k) => team.everyone[k].n)).toEqual([43, 18, 33, 10]);
  expect(team.meta.team_min_open).toBe(3);
  const thirty = await data(await as('ines'), 'team?days=30');
  expect(thirty.people.map((p: any) => p.finished.n)).toEqual(PEOPLE.map((p) => p[5]));
});

test('seed: initiatives', async ({ as }) => {
  const mira = await as('mira');
  for (const days of [7, 30] as const) {
    const i = await data(mira, `initiatives?days=${days}`);
    expect(i.visible).toBe(true);
    expect(i.facts).toEqual(INITIATIVE_FACTS);
    expect(i.groups.map((g: any) => g.status.name)).toEqual(Object.keys(INITIATIVES));
    for (const group of i.groups) {
      expect(group.items.map((it: any) => [it.subject, it.health, it.late_days, it.subs.total, days === 7 ? it.updates : null]))
        .toEqual(INITIATIVES[group.status.name].map(([subject, health, late, subs, seven]) => [subject, health, late, subs, days === 7 ? seven : null]));
      if (days === 30) expect(group.items.map((it: any) => it.updates)).toEqual(INITIATIVES[group.status.name].map((row) => row[5]));
    }
    expect(i.groups[0].items[3].subject).toHaveLength(90);
    expect(i.groups[0].items[3].subject).toBe(LONG_SUBJECT);
  }
  // teo can open the Initiatives project too; zed can open nothing
  expect((await data(await as('teo'), 'initiatives?days=7')).visible).toBe(true);
  const zed = await as('zed');
  expect((await data(zed, 'initiatives?days=7')).visible).toBe(false);
  const empty = await data(zed, 'overview?days=7');
  expect(empty.pipeline.map((s: any) => s.now.n)).toEqual([0, 0, 0, 0, 0, 0, 0]);
  expect(empty.trackers).toEqual([]);
  expect(empty.gauges.initiatives_on_time).toBeNull();
});
