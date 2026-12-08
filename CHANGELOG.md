# Changelog

## 0.1.0

- Settings (one JSON document, checked on read, with a settings page that shows errors and warnings), the viewer's scope and period, issue-list filters that give a number and its link from one `IssueQuery`, and the `/pulse/api/overview` data route.
- Overview numbers: pipeline stages (now, moved in during the period, reopened), the waiting, untouched, on-hold, opened and closed numbers, gauges, a weekly opened and closed series, tracker rows (top 7 and the rest) and the Security task note, all for the viewer's own tickets. The initiatives gauge (active initiatives whose target date is today or later) is filled in, and is empty for a viewer who cannot open the Initiatives project.
- Team: people in roles (ordered groups, first match wins, everyone else is Other), finished tickets credited to whoever was assigned when the ticket reached Done, Released or Closed, role rows (also the Overview's `roles`) and people with enough open tickets, at `/pulse/api/team`.
- Initiatives at `/pulse/api/initiatives`: the initiatives the viewer can open, grouped by status in the configured order, each with stage, health, target date, days late, owner, impact, its sub-tickets by bucket across every project (only those the viewer can open, none in archived projects), the projects they are in, and the history entries in the period. A fixed number of grouped queries. The project filter does not narrow initiatives; the period only affects updates.
- An issue-list filter with an empty `=` list (for example a bucket with no status on this install) counts zero without a query. One Settings parse per request.
- Cache: each viewer's payload is kept for `cache_minutes` (default 5) per page and period and project, a changed setting, a new day for the viewer or a new plugin version replaces the entry under the same key, and `refresh=1` forces a recount at most once a minute (the meta says when: `computed_at`, `refresh_after`). Computing is logged with its time.
- Scaffold: the `/pulse` page shell with its own layout, a top menu item for logged-in users, and tests in Docker on Redmine 6.1 and 7.0.
