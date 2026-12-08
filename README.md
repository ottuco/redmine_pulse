# Pulse for Redmine

Pulse adds a full-page view to Redmine at `/pulse`: live ticket counts for a team, counted for whoever is looking, so every number matches what that person can open. It works on stock Redmine 6.1 and 7.0 and uses no tables of its own.

Pulse 0.1.0 is a scaffold: the app shell (top bar with the three tabs, project and period filters and the "Updated N min ago" button, footer, error states) and the **Pulse** item in the top menu (for logged-in users). The three pages (Overview, Initiatives, Team) are coming.

## Settings

Administration > Plugins > Pulse: one JSON document with the root project, the Initiatives project, the bucket of each status, the pipeline stages (a stage with `"new": true` carries a "New" tag), the security tracker, the groups behind each role and the initiative custom fields. Pulse is not ready (the data answers 503 `not_configured`) until the JSON is valid and has a root project and at least one bucket. An id that no longer exists (a deleted status, group or field) is skipped and listed under the textarea, and shown to admins in the page's data. Defaults and the full shape: `Pulse::Settings::DEFAULTS` in `lib/pulse/settings.rb`.

## Install

```sh
cd /path/to/redmine/plugins
git clone --branch v0.1.0 https://github.com/ottuco/redmine_pulse.git pulse
# restart Redmine
```

The folder must be called `pulse`.

## Develop

Everything runs in Docker against a stock Redmine; nothing is installed on the host.

```sh
bin/test 6.1                                        # tests + production boot check
bin/test 7.0
bin/test 6.1 TEST=integration/pulse_page_test.rb    # one file
bin/test 6.1 SERVER=1                               # serve http://localhost:3000 (admin / admin)
bin/e2e 6.1                                         # Playwright against a seeded demo company (also 7.0)
bin/e2e 6.1 KEEP=1 APP_ONLY=1                       # leave the demo on http://127.0.0.1:3002 (users in test/e2e_seed.rb)
```

The front end is in `frontend/` (Vue 3, TypeScript, Vite, Tailwind, shadcn-vue, Unovis; Node 22). Its build is committed under `assets/`, so the server needs no Node:

```sh
cd frontend
npm ci
npm run typecheck
npm run build        # writes assets/javascripts/pulse.js, assets/stylesheets/pulse.css and the font
```

## License

MIT, see `LICENSE`. The bundled font, Instrument Sans, is under the SIL Open Font License 1.1 (`assets/OFL.txt`).
