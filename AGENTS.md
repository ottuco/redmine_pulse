# Pulse for Redmine

A Redmine plugin (id `pulse`, folder `plugins/pulse`) that adds a full-page "Pulse" view to Redmine at `/pulse`: live, cached, per-viewer ticket counts for a team. Users and admins read `README.md`; this file is for people and coding agents changing the code.

## Layout

- `init.rb`: registration, version, settings defaults, top menu item.
- `lib/pulse/settings.rb`: `Pulse::Settings`, the typed, checked view of the one JSON string in `Setting.plugin_pulse['config']` (`ready?`, `warnings`, bucket and role readers). `app/views/settings/_pulse.html.erb` is its settings page (one textarea, errors and warnings above it).
- `lib/pulse/scope.rb`: `Pulse::Scope`, the viewer's project (inside the root tree, without Initiatives) and period in their time zone.
- `lib/pulse/filter.rb`: `Pulse::Filter`, one issue-list filter giving the list's `url` and its `count` from Redmine's own `IssueQuery`, built from the same parameters, so a number and its list cannot disagree.
- `lib/pulse/history.rb`: `Pulse::History`, SQL over journals and issues for what no filter gives exactly: status changes in the period (`moves_into`, `moves_into_each`), finished tickets per person (`finished`), and opened and closed per week (`weekly`), and history entries on a ticket and its descendants (`updates_for`, `last_activity_for`).
- `lib/pulse/overview.rb`: `Pulse::Overview`, the Overview payload. Exact numbers come from a few grouped `Filter#count_by` queries (per status, per tracker), never one query per number. Its `roles` are the Team's; its initiative gauge comes from `Initiatives#on_time_counts`.
- `lib/pulse/roles.rb`: `Pulse::Roles`, person to role from the mapped groups (first match wins, else `other`; Other has no group, so its people are those the caller passes). `lib/pulse/tallies.rb`: tickets per assignee and status (all, untouched), two grouped queries run once per scope and shared by the Overview and the Team. `lib/pulse/team.rb`: `Pulse::Team`, the role rows (each figure a `Num` over the role's people listed as assignees), the `everyone` row over all of them, and the people. `History#finished` credits finished tickets to the assignee at the move.
- `lib/pulse/initiatives.rb`: `Pulse::Initiatives`, the Initiatives payload (initiatives of the Initiatives project the viewer can open, their custom fields, sub-tickets by bucket from the nested set in any project, updates) in a fixed number of grouped queries; `on_time_counts` feeds the Overview gauge. Not narrowed by the project filter.
- `lib/pulse/cache.rb`: `Pulse::Cache`, every API payload per viewer in `Rails.cache` for `cache_minutes`, and the forced recount (`?refresh=1`, allowed once an entry is 60 s old). The key holds only the viewer, page, params, time zone and locale (nothing that changes daily: FileStore deletes a file only when its key is read again); the entry also holds the viewer's day, the settings digest and the plugin version, and a mismatch recomputes under the same key. It owns `meta.computed_at` and `meta.refresh_after`. Logs `pulse: <page> computed in <ms> ms for user <id>` when it computes.
- `config/routes.rb`: the data routes (above) and the page route. `config/locales/en.yml`: server-side text.
- `app/controllers/pulse_controller.rb`: the page shell. `app/controllers/pulse_api_controller.rb`: the JSON (401, 503 `not_configured`, 404). `app/views/layouts/pulse.html.erb`: its own layout (no Redmine chrome).
- `frontend/`: the Vue 3 + TypeScript app (Vite, Tailwind v4, shadcn-vue, Unovis). `src/main.ts` starts it from the layout's `data-config`; `src/api/types.ts` is the API contract (the same keys as the Ruby payloads); `src/api/client.ts` is the one place that talks to `/pulse/api/*` (401, or a non-JSON answer that is OK or was redirected, sends the viewer to log in again; a non-JSON error answer, 503, 404 and other failures become states of the shell); `src/router.ts` and `src/composables/useFilters.ts` keep the page and the filters (`days`, `project`, `role`) in the address; `src/AppShell.vue` (with `src/shell/*`) is the top bar, tabs, filters, "Updated N min ago" button, warnings, footer and error states, loads the current page's data and hands it to the page through `usePageData`; `src/pages/*` are the three pages; `src/components/*` are the Overview's parts (`PipelineBand` hand-built; `GaugeRing`, `TrendChart` on Unovis; `StackBar` and `BucketBars` plain HTML on one shared scale, because Unovis' stacked bar has no gaps between segments; `NumLink` for every number that opens a list); import Unovis components from their `@unovis/vue/components/...` paths, the package root pulls the map library into the build; `src/copy.ts` holds every word the app shows; `src/styles.css` holds the tokens (colours, font, motion). `src/components/ui/` is shadcn-vue's copied-in source.
- `assets/javascripts/pulse.js`, `assets/stylesheets/pulse.css` and the font `assets/stylesheets/*.woff2`: the committed build of `frontend/` (never edit; see `.claude/rules/code.md`).
- `test/integration/`: Rails tests. `test/e2e_seed.rb` is the fictional company the browser tests run on (`e2e/`: Playwright specs, `helpers/` for signing in and for the Pulse shell). `test/support/world.rb` builds a small fictional company (`PulseWorld`); `assert_matches_list` (in `test/test_helper.rb`) checks a number against the list its link opens.

## Commands

The tests run in Docker against a stock Redmine release; nothing of them is installed on the host. Only the front end build needs Node 22 and npm on the host.

- `bin/test 6.1` and `bin/test 7.0`: integration tests plus a production boot check. `TEST=integration/<file>.rb` runs one file.
- `bin/e2e 6.1` and `bin/e2e 7.0`: Playwright against a seeded Redmine (`GREP=shell` runs the matching specs, `KEEP=1` leaves the demo on http://127.0.0.1:3002). Docker only.
- `cd frontend && npm ci && npm run typecheck && npm run build`: the front end (Node 22). The build writes into `assets/`; commit it with the source change. `npm run dev` rebuilds on every change.

## Rules

The rules live in `.claude/rules/`, one file per topic. A file's `paths` frontmatter lists the files it applies to; a file without `paths` applies everywhere. Read the matching rule files before changing code.
