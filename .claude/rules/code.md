---
paths:
  - "init.rb"
  - "app/**"
  - "lib/**"
  - "config/**"
  - "assets/**"
  - "frontend/**"
---

# Plugin code

- Must run on Redmine 6.1 (Rails 7.2) and 7.0 (Rails 8.1). No Redmine 7-only APIs, no core patches, no tables.
- Every number respects the viewer's visibility (`Issue.visible`, `IssueQuery` as `User.current`). Anonymous users get a login redirect (page) or 401 (API). Endpoints return counts, never ticket rows.
- User-facing text goes in `config/locales/en.yml` (server) and `frontend/src/copy.ts` (the app); say "Redmine", never a company's name for it. Log lines start with `glance:` and are lowercase.
- `assets/javascripts/glance.js`, `assets/stylesheets/glance.css` and the font beside it are build output (`cd frontend && npm run build`, committed: the server has no Node); edit the source in `frontend/`, never the output. CI rebuilds and fails if `assets/` differs.
- The font sits next to the stylesheet on purpose: Redmine 6.1 serves `assets/<dir>/<file>` as `plugin_assets/glance/<dir>/<file>` and Redmine 7.0 as `plugin_assets/glance/<file>`, and only a `./name` reference to a file in the same folder resolves on both.
- `frontend/src/components/ui/` is shadcn-vue's copied-in source: change it freely (no shadows, our tokens), but keep what it imports.
