# frozen_string_literal: true

Redmine::Plugin.register :pulse do
  name 'Pulse'
  author 'Ottu'
  url 'https://github.com/ottuco/redmine_pulse'
  author_url 'https://ottu.com'
  description 'A full-page view of live, per-viewer ticket counts for a team: overview, initiatives and team.'
  version '0.1.0'
  requires_redmine version_or_higher: '6.1.0'
  # One JSON string, edited in a textarea on the settings page (see Pulse::Settings).
  settings default: { 'config' => JSON.pretty_generate(Pulse::Settings::DEFAULTS) }, partial: 'settings/pulse'

  menu :top_menu, :pulse, { controller: 'pulse', action: 'show' },
       caption: :label_pulse, if: proc { User.current.logged? }
end
