// What test/e2e_seed.rb builds, as numbers the page specs can assert. 00-seed.spec.ts checks every value here against
// the data the app gets, so a change of the seed that moves a number fails there first.
//
// The seed dates everything as "noon, N days ago", so these hold at any hour of any day (the weekly series is the
// one thing that depends on the weekday, and is not listed). People: mira (administrator, Leads), teo, kai, luz
// (Developers), ines (QA), omar (DevOps), rafa (CSD), noor (PMs), sol (member of no group: Other), zed (active, a
// member of nothing). Projects: Atlas (atlas) with Atlas API (atlas-api), Atlas Web (atlas-web) and Initiatives
// (initiatives, the Initiatives page).

// [label, now, moved in the period, reopened]; Released shows only the moves into it
type Stage = [string, number, number | null, number | null];

export const OVERVIEW = {
  all7: {
    pipeline: [
      ['New', 1234, 0, null], ['In Progress', 25, 24, 3], ['In Review', 9, 9, null], ['In QA', 7, 7, null],
      ['In UAT', 2, 2, null], ['Done', 17, 13, null], ['Released', 12, null, null],
    ] as Stage[],
    waiting: 18, waitingStale: 6, hold: 5, opened: 99, closed: 25,
    gauges: { closed: 25, opened: 99, open: 1317, fresh: 550, security_started: 4, security_open: 10, security_new_urgent: 4,
              initiatives_on_time: 3, initiatives_active: 5, initiatives_late: 2, initiatives_no_target: 0 },
    // top 7 trackers, then the rest in one row
    trackers: [['Task', 427], ['Bug', 295], ['Feature request', 101], ['Story', 100], ['Improvement', 99], ['Support request', 99],
               ['Epic', 93], ['Other 2 trackers', 103]] as [string, number][],
    security: { open: 10, never_started: 6, urgent: 5, oldest_days: 120, closed: 1 },
  },
  // 30 days: the same open tickets, more moves and more opened and closed
  all30: { done: [17, 25], released: 15, opened: 543, closed: 28 },
  // one project (atlas-api, atlas-web), 7 days. zed, who can open nothing, gets zeros everywhere and no initiatives.
  api7: { pipeline: [['New', 617, 0, null], ['In Progress', 13, 12, 1], ['In Review', 6, 6, null], ['In QA', 4, 4, null],
                     ['In UAT', 2, 2, null], ['Done', 8, 7, null], ['Released', 7, null, null]] as Stage[], waiting: 9, opened: 50, closed: 14 },
  // nothing in In UAT here, and nothing moved into it: the "New" tag stays
  web7: { pipeline: [['New', 617, 0, null], ['In Progress', 12, 12, 2], ['In Review', 3, 3, null], ['In QA', 3, 3, null],
                     ['In UAT', 0, 0, null], ['Done', 9, 6, null], ['Released', 5, null, null]] as Stage[], waiting: 9, opened: 49, closed: 11 },
};

// By role (7 days): [key, label, people, open tickets, finished in the period, untouched 30+ days]
export const ROLES: [string, string, number, number, number, number][] = [
  ['devs', 'Developers', 3, 46, 24, 2], ['pms', 'PMs', 1, 14, 1, 4], ['qa', 'QA', 1, 7, 0, 0], ['devops', 'DevOps', 1, 6, 3, 1],
  ['csd', 'CSD', 1, 7, 4, 2], ['leads', 'Leads', 1, 5, 1, 1], ['other', 'Other', 1, 3, 0, 0],
];

// People with 3 or more open tickets, most worked on first: [name, role, being worked on, waiting, finished 7 days,
// finished 30 days, untouched 30+ days]. Teo's 6 include a ticket he moved to Done (3 days ago) that Mira then took
// over and released: the credit stays with Teo. Mira's single finished ticket is one she released with no Done move
// in the period, and with a 30-day period the earlier Done move of that ticket goes to its assignee at that time.
export const PEOPLE: [string, string, number, number, number, number, number][] = [
  ['Teo Marin', 'devs', 12, 1, 6, 9, 2], ['Kai Moreau', 'devs', 10, 2, 8, 10, 0], ['Luz Herrera', 'devs', 8, 0, 10, 11, 0],
  ['Ines Duarte', 'qa', 6, 1, 0, 0, 0], ['Noor Haddad', 'pms', 3, 3, 1, 3, 4], ['Rafa Okoye', 'csd', 1, 6, 4, 4, 2],
  ['Omar Selim', 'devops', 1, 4, 3, 4, 1], ['Mira Lund', 'leads', 1, 0, 1, 3, 1], ['Sol Varga', 'other', 1, 1, 0, 0, 0],
];
export const UNMAPPED = 1; // people in no role group who hold an open ticket (Sol)

export const LONG_SUBJECT = 'Unify the reporting, reconciliation and settlement exports into one shared export pipeline'; // 90 characters

// Initiatives by status group in display order, each group by updates in the period (most first):
// [subject, status, health, days late (negative: still ahead; null: no target or a closed status, Completed), sub-tickets, updates in 7 days, updates in 30 days]
export const INITIATIVES: Record<string, [string, string | null, number | null, number, number, number][]> = {
  Active: [
    ['Payments platform migration', 'healthy', -30, 6, 8, 10], ['Mobile SDK refresh', 'healthy', 45, 4, 7, 8],
    ['Checkout redesign', 'at_risk', 100, 3, 6, 7], [LONG_SUBJECT, 'at_risk', -75, 3, 4, 4],
  ],
  Live: [['Unified status page', 'healthy', 20, 8, 14, 14]],
  'In Review': [['Fraud rules engine', 'healthy', -10, 5, 9, 9]],
  Planned: [['Partner portal', null, -120, 2, 2, 2], ['Self-serve onboarding', null, null, 0, 0, 0]], // Partner portal has a target (ahead) and no health; Self-serve onboarding has no target, no health and no sub-tickets
  Blocked: [['Regional expansion', 'critical', -5, 2, 5, 5]],
  Completed: [['Legacy API retirement', 'healthy', null, 5, 7, 7]],
};
// 5 are active (Active and In Review), 2 of them are past their target date, and 1 of those is still marked Healthy
// (Mobile SDK refresh); 9 of the 10 have sub-tickets.
export const INITIATIVE_FACTS = { active: 5, late_active: 2, late_healthy: 1, with_subs: 9, total: 10 };
