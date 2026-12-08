# Changelog

## 0.1.0

- Settings (one JSON document, checked on read, with a settings page that shows errors and warnings), the viewer's scope and period, issue-list filters that give a number and its link from one `IssueQuery`, and the `/pulse/api/overview` data route.
- Overview numbers: pipeline stages (now, moved in during the period, reopened), the waiting, untouched, on-hold, opened and closed numbers, gauges, a weekly opened and closed series, tracker rows (top 7 and the rest) and the Security task note, all for the viewer's own tickets. Roles and initiative gauges follow.
- An issue-list filter with an empty `=` list (for example a bucket with no status on this install) counts zero without a query. One Settings parse per request.
- Scaffold: the `/pulse` page shell with its own layout, a top menu item for logged-in users, and tests in Docker on Redmine 6.1 and 7.0.
