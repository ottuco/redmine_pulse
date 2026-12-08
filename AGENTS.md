# Pulse for Redmine

A Redmine plugin (id `pulse`, folder `plugins/pulse`) that adds a full-page "Pulse" view to Redmine at `/pulse`: live, cached, per-viewer ticket counts for a team. Users and admins read `README.md`; this file is for people and coding agents changing the code.

## Layout

- `init.rb`: registration, version, settings defaults, top menu item.
- `lib/pulse/settings.rb`: `Pulse::Settings`, the typed, checked view of the one JSON string in `Setting.plugin_pulse['config']` (`ready?`, `warnings`, bucket and role readers). `app/views/settings/_pulse.html.erb` is its settings page (one textarea, errors and warnings above it).
- `lib/pulse/scope.rb`: `Pulse::Scope`, the viewer's project (inside the root tree, without Initiatives) and period in their time zone.
- `lib/pulse/filter.rb`: `Pulse::Filter`, one issue-list filter giving the list's `url` and its `count` from Redmine's own `IssueQuery`, built from the same parameters, so a number and its list cannot disagree.
- `lib/pulse/history.rb`: `Pulse::History`, SQL over journals and issues for what no filter gives exactly: status changes in the period (`moves_into`, `moves_into_each`), finished tickets per person (`finished`), and opened and closed per week (`weekly`), and history entries on a ticket and its descendants (`updates_for`, `last_activity_for`).
- `lib/pulse/overview.rb`: `Pulse::Overview`, the Overview payload. Exact numbers come from a few grouped `Filter#count_by` queries (per status, per tracker), never one query per number. Its `roles` are the Team's; its initiative gauge comes from `Initiatives#on_time_counts`.
- `lib/pulse/roles.rb`: `Pulse::Roles`, person to role from the mapped groups (first match wins, else `other`; Other has no group, so its people are those the caller passes). `lib/pulse/tallies.rb`: tickets per assignee and status (all, untouched), two grouped queries run once per scope and shared by the Overview and the Team. `lib/pulse/team.rb`: `Pulse::Team`, the role rows and the people. `History#finished` credits finished tickets to the assignee at the move.
- `lib/pulse/initiatives.rb`: `Pulse::Initiatives`, the Initiatives payload (initiatives of the Initiatives project the viewer can open, their custom fields, sub-tickets by bucket from the nested set in any project, updates) in a fixed number of grouped queries; `on_time_counts` feeds the Overview gauge. Not narrowed by the project filter.
- `lib/pulse/cache.rb`: `Pulse::Cache`, every API payload per viewer in `Rails.cache` for `cache_minutes`, and the forced recount (`?refresh=1`, allowed once an entry is 60 s old). The key holds only the viewer, page, params, time zone and locale (nothing that changes daily: FileStore deletes a file only when its key is read again); the entry also holds the viewer's day, the settings digest and the plugin version, and a mismatch recomputes under the same key. It owns `meta.computed_at` and `meta.refresh_after`. Logs `pulse: <page> computed in <ms> ms for user <id>` when it computes.
- `config/routes.rb`: the data routes (above) and the page route. `config/locales/en.yml`: server-side text.
- `app/controllers/pulse_controller.rb`: the page shell. `app/controllers/pulse_api_controller.rb`: the JSON (401, 503 `not_configured`, 404). `app/views/layouts/pulse.html.erb`: its own layout (no Redmine chrome).
- `assets/javascripts/pulse.js`, `assets/stylesheets/pulse.css`: the app and its look.
- `test/integration/`: Rails tests. `test/support/world.rb` builds a small fictional company (`PulseWorld`); `assert_matches_list` (in `test/test_helper.rb`) checks a number against the list its link opens.

## Commands

All in Docker against a stock Redmine release; nothing is installed on the host.

- `bin/test 6.1` and `bin/test 7.0`: integration tests plus a production boot check. `TEST=integration/<file>.rb` runs one file.

## Rules

The rules live in `.claude/rules/`, one file per topic. A file's `paths` frontmatter lists the files it applies to; a file without `paths` applies everywhere. Read the matching rule files before changing code.
