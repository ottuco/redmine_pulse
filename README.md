# Glance for Redmine

Glance adds a full-page view to Redmine at `/glance` that shows, in a few seconds, how busy a team is: what is being worked on, what is stuck, what is late, and who carries it. The counts are live, cached for a few minutes, and worked out for whoever is looking, so every number matches what that person can open in Redmine. Every number is a link to the Redmine issue list behind it.

It works on stock Redmine 6.1 and 7.0 and adds no database tables, no migrations and no core patches. The page has three tabs (Overview, Initiatives, Team) and is in English.

## What each page shows

**Overview.** One sentence (closed and opened in the period, how many are being worked on, how many wait on someone), then:

- **The pipeline:** one bar per stage you define (for example New, In progress, In review, Done, Released) with the number of tickets in it now and how many moved in during the period. Under it, the tickets waiting on someone (and how many of those are untouched for 30 days or more) and the ones on hold.
- **Four gauges:** closing pace (closed against opened in the period), tickets kept fresh (open tickets changed in the last 30 days), security tickets started, and initiatives on time.
- **A line chart** of tickets opened and closed per week, the last 8 weeks.
- **Stacked bars by tracker** (the 7 biggest, then the rest in one row; the Security tracker carries a note) and **by team** (one bar per role; a row opens the Team page for that role).

**Initiatives.** The tickets of one project that holds your initiatives, in one table per status group, busiest first: stage and next stage, target date ("6 weeks late" or "in 4 weeks"), health, a thin bar of the sub-tickets by bucket (across every project), and the updates in the period. A callout counts the active initiatives past their target date (and how many of those are still marked healthy) and the initiatives that have sub-tickets. Impact chips filter the tables. A row opens a side panel (`/glance/initiatives/<id>`) with the owner, dates, the sub-tickets by bucket, the projects they are in and the last activity.

**Team.** A role filter (Everyone, then each role with its people count), four totals for the selection (being worked on, waiting on someone, finished in the period, untouched for 30 days or more) and a table of the people with enough open tickets, most worked on first, each with a stacked bar of their tickets. Your own row is marked "You". Finished tickets are credited to whoever was the assignee when the ticket reached a finished status.

The top bar has a project filter (the nested projects you can open), a period filter (last 7 or 30 days) and an "Updated N min ago" button. Filters live in the address, so a link can be shared. Numbers that Redmine has no exact filter for (tickets that moved into a status, finished tickets) link to the nearest list and say so in their tooltip.

## Who sees what

Every logged-in user gets a **Glance** item in the top menu and all three pages. Anonymous visitors are sent to the login page (the data answers 401).

**Every number counts only the tickets the viewer can open**, by the rule Redmine uses for its own issue lists: project membership, the role's issue visibility, private tickets. Two people looking at the same page can see different numbers, and each number's link opens the list that gives it for that person. A viewer who cannot open the root project still sees the counts of the projects they can open, without links and without the root project's name.

- Names on the Team page are shown to everyone, but each person's numbers count only the tickets the viewer can open.
- A viewer who cannot open the Initiatives project sees a message instead of the initiatives, and no initiatives gauge. Sub-tickets in projects the viewer cannot open, or in archived projects, are not counted.
- The data holds counts, never ticket rows.

## Install

```sh
cd /path/to/redmine/plugins
git clone --branch v0.1.0 https://github.com/ottuco/redmine_glance.git glance
# restart Redmine
```

The folder must be called `glance`. There are no migrations. Then open Administration, Plugins, Glance, **Configure** and fill in the settings below. Until they are valid (a root project and at least one bucket), the data answers 503 and the page says Glance is not set up.

## Settings

All settings are one JSON document in a text area. Ids are Redmine ids (shown in the address of a project, status, tracker, group, priority or custom field). Ids can be numbers or numeric strings; the keys of `buckets` are strings, as JSON requires. Anything that no longer exists (a deleted status, group or field) is skipped and listed under the text area, and shown to administrators at the top of the page.

A complete example (fictional ids):

```json
{
  "root_project_id": 1,
  "initiatives_project_id": 9,
  "buckets": {
    "1": "new",
    "2": "working",
    "3": "working",
    "4": "working",
    "5": "working",
    "6": "waiting",
    "7": "waiting",
    "8": "hold",
    "9": "done"
  },
  "pipeline": [
    { "label": "New", "status_ids": [1] },
    { "label": "In progress", "status_ids": [2, 5] },
    { "label": "In review", "status_ids": [3] },
    { "label": "In QA", "status_ids": [4], "new": true },
    { "label": "Done", "status_ids": [9] }
  ],
  "released_status_id": 10,
  "finished_status_ids": [9, 10, 11],
  "security_tracker_id": 4,
  "urgent_priority_ids": [5, 6],
  "roles": [
    { "key": "leads", "label": "Leads", "group_ids": [21], "position": 1 },
    { "key": "ops", "label": "Operations", "group_ids": [22], "position": 2 },
    { "key": "qa", "label": "QA", "group_ids": [23], "position": 3 },
    { "key": "devs", "label": "Developers", "group_ids": [24, 25], "position": 4 }
  ],
  "initiative_fields": {
    "stage": 31,
    "next_stage": 32,
    "health": 33,
    "target": 34,
    "impact": 35,
    "owner": 36
  },
  "initiative_groups": [12, 13, 14, 15],
  "initiative_active_status_ids": [12, 14],
  "health_values": { "healthy": "Healthy", "at_risk": "At risk", "critical": "Critical" },
  "cache_minutes": 5,
  "team_min_open": 3
}
```

| Key | What it does |
|---|---|
| `root_project_id` | **Required.** The project whose tree is counted: the project and its active subprojects. The project filter offers the projects of this tree that the viewer can open. |
| `initiatives_project_id` | The project that holds the initiatives. Its tickets are left out of the Overview and Team counts and are the Initiatives page. Empty: the Initiatives page has nothing to show, there is no initiatives gauge, and every subproject counts. |
| `buckets` | **Required, at least one.** Which bucket each status belongs to: `new` (not started), `working`, `waiting` (on someone: feedback, blocked), `hold` (on hold, drawn apart) or `done` (done, not released). An open status that is not listed counts as "other": it is in the totals and tooltips, not in a bucket. |
| `pipeline` | The stages of the Overview band, left to right. Each has a `label` and the `status_ids` it covers. The first status is the stage's own; the others are tickets sent back into it (shown as "N reopened"). The stage takes its colour from the bucket of its first status. `"new": true` (optional) puts a "New" tag on a stage the team has only just started to use; remove it when it is no longer new. |
| `released_status_id` | Shown as the last stage. Released tickets are closed, so it shows only how many moved into it in the period. |
| `finished_status_ids` | The statuses that count as finished (for example Done, Released, Closed; not Rejected). A ticket counts once, at its first such move in the period, for whoever was assigned at that moment. |
| `security_tracker_id` | The tracker of the security note under the tracker bars and of the "security started" gauge. Empty: no security gauge. |
| `urgent_priority_ids` | The priorities counted as urgent in that note. |
| `roles` | The teams on the Team page and the Overview. Each has a short `key` (`other` and `everyone` are reserved and skipped with a warning), a `label`, the `group_ids` of the Redmine groups that make up the role, and a `position` (the order they are shown in; without one, the order in the list). A person in several mapped groups takes the **first role in the list**, whatever the positions. People in no mapped group are the **Other** role, which is automatic and always last. Roles come from groups, not from Redmine's project roles. |
| `initiative_fields` | The issue custom fields the Initiatives page reads, by name: `stage`, `next_stage`, `health` (a list), `target` (a date), `impact` (a list) and `owner` (a user, or text). A name you leave out shows as empty. A field the viewer may not see is shown as empty for them. |
| `initiative_groups` | The initiative statuses that get a table, in order. Other statuses in use follow, in Redmine's status order. |
| `initiative_active_status_ids` | The statuses of an active initiative. The gauge and the callout count only these. |
| `health_values` | The values of the health field that mean healthy, at risk and critical, matched ignoring case and spaces. |
| `cache_minutes` | How long a viewer's page is kept (default 5; see below). |
| `team_min_open` | How many open tickets a person needs to get a row on the Team page (default 3). |

An initiative counts as **on time** when it is active and its target date is today or later, **late** when its target date has passed, and **without a target** when it has none. The gauge shows on time out of active, and the sentence under it names the late ones and, if there are any, the ones without a target date.

## The cache

Each viewer's page is kept in Rails' cache (the cache store Redmine is configured with; the default is the file store) for `cache_minutes`, one entry per viewer, page, period, project, time zone and language. Entries are replaced when the settings change, when the viewer's day changes and when the plugin is updated. The "Updated N min ago" button (or `?refresh=1` on the data) recounts at once, but only when the entry is at least 60 seconds old, so recounting on every request still costs one count a minute per page and viewer. The cost of a count is a fixed number of grouped queries, whatever the number of tickets, people or initiatives.

Because the cache is per viewer, a change of someone's project membership shows up after at most `cache_minutes`.

## Known gaps

- The page and its data are English only.
- Initiatives ignore the project filter, and the period only changes their update counts.
- The data is read with the browser session. It does not accept a REST API key.
- Counts are exact for every number that Redmine can filter on. "Moved in", "finished" and the Released stage have no such filter; their links open the nearest list and say so.

## Develop

Everything runs in Docker against a stock Redmine; nothing is installed on the host.

```sh
bin/test 6.1                                        # tests + production boot check
bin/test 7.0
bin/test 6.1 TEST=integration/glance_page_test.rb    # one file
bin/test 6.1 SERVER=1                               # serve http://localhost:3000 (admin / admin)
bin/e2e 6.1                                         # Playwright against a seeded demo company (also 7.0)
bin/e2e 6.1 KEEP=1 APP_ONLY=1                       # leave the demo on http://127.0.0.1:3002 (users in test/e2e_seed.rb)
```

The tests go through the real routes, and every exact number is checked against the list its link opens. The front end is in `frontend/` (Vue 3, TypeScript, Vite, Tailwind, shadcn-vue, Unovis; Node 22). Its build is committed under `assets/`, so the server needs no Node, and CI fails if the committed build differs from the source:

```sh
cd frontend
npm ci
npm run typecheck
npm run build        # writes assets/javascripts/glance.js, assets/stylesheets/glance.css and the font
```

`AGENTS.md` describes the code layout.

## License

MIT, see `LICENSE`. The bundled font, Instrument Sans, is under the SIL Open Font License 1.1 (`assets/OFL.txt`).
