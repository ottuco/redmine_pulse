# Pulse for Redmine

A Redmine plugin (id `pulse`, folder `plugins/pulse`) that adds a full-page "Pulse" view to Redmine at `/pulse`: live, cached, per-viewer ticket counts for a team. Users and admins read `README.md`; this file is for people and coding agents changing the code.

## Layout

- `init.rb`: registration, version, settings defaults, top menu item.
- `lib/pulse/settings.rb`: the settings defaults (one JSON string, `Pulse::Settings::DEFAULTS`).
- `config/routes.rb`: the page route. `config/locales/en.yml`: server-side text.
- `app/controllers/pulse_controller.rb`: the page shell. `app/views/layouts/pulse.html.erb`: its own layout (no Redmine chrome).
- `assets/javascripts/pulse.js`, `assets/stylesheets/pulse.css`: the app and its look.
- `test/integration/`: Rails tests.

## Commands

All in Docker against a stock Redmine release; nothing is installed on the host.

- `bin/test 6.1` and `bin/test 7.0`: integration tests plus a production boot check. `TEST=integration/<file>.rb` runs one file.

## Rules

The rules live in `.claude/rules/`, one file per topic. A file's `paths` frontmatter lists the files it applies to; a file without `paths` applies everywhere. Read the matching rule files before changing code.
