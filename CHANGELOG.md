# Changelog

## 0.1.0

First release. A full-page **Glance** view at `/glance` for Redmine 6.1 and 7.0, for every logged-in user, with no database tables and no migrations.

- **Overview:** the pipeline of stages (tickets now, moved in during the period, reopened), tickets waiting on someone and on hold, four gauges (closing pace, tickets kept fresh, security started, initiatives on time), opened and closed per week, stacked bars by tracker (with a Security tracker note) and by team.
- **Initiatives:** the initiatives of one project grouped by status, with stage, target date, health, owner, impact, sub-tickets by bucket across every project, and updates in the period. A callout counts the active initiatives past their target date and those with sub-tickets, impact chips filter the tables, and a side panel opens at `/glance/initiatives/<id>`. An active initiative with no target date is neither on time nor late: the Overview sentence names how many are late and how many have no target date.
- **Team:** roles built from Redmine groups (first match wins, everyone else is Other), a role filter, totals per role and for everyone, and a table of the people with enough open tickets. Finished tickets are credited to whoever was the assignee when the ticket reached a finished status.
- **Every number counts only the tickets the viewer can open,** and links to the Redmine issue list that gives it. Numbers Redmine has no exact filter for say they are approximate. Anonymous visitors are sent to the login page.
- Project filter, period filter (7 or 30 days, in the viewer's time zone) and role filter, all kept in the address.
- Settings: one JSON document on the plugin's settings page, checked whenever it is read, with errors and warnings shown under it.
- Counts are cached per viewer for `cache_minutes` (default 5). The "Updated N min ago" button recounts once an entry is a minute old.
