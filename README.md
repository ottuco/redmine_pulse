# Pulse for Redmine

Pulse adds a full-page view to Redmine at `/pulse`: live ticket counts for a team, counted for whoever is looking, so every number matches what that person can open. It works on stock Redmine 6.1 and 7.0 and uses no tables of its own.

Pulse 0.1.0 is a scaffold: the page shell and the **Pulse** item in the top menu (for logged-in users). The pages themselves are coming.

## Settings

Administration > Plugins > Pulse: one JSON document with the root project, the Initiatives project, the bucket of each status, the pipeline stages, the security tracker, the groups behind each role and the initiative custom fields. Pulse is not ready (the data answers 503 `not_configured`) until the JSON is valid and has a root project and at least one bucket. An id that no longer exists (a deleted status, group or field) is skipped and listed under the textarea, and shown to admins in the page's data. Defaults and the full shape: `Pulse::Settings::DEFAULTS` in `lib/pulse/settings.rb`.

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
```

## License

MIT, see `LICENSE`.
