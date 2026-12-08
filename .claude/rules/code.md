---
paths:
  - "init.rb"
  - "app/**"
  - "lib/**"
  - "config/**"
  - "assets/**"
---

# Plugin code

- Must run on Redmine 6.1 (Rails 7.2) and 7.0 (Rails 8.1). No Redmine 7-only APIs, no core patches, no tables.
- Every number respects the viewer's visibility (`Issue.visible`, `IssueQuery` as `User.current`). Anonymous users get a login redirect (page) or 401 (API). Endpoints return counts, never ticket rows.
- User-facing text goes in `config/locales/en.yml`. Log lines start with `pulse:` and are lowercase.
- `assets/javascripts/pulse.js` and `assets/stylesheets/pulse.css` are build output once the front end exists; edit the source in `frontend/`, not the output.
