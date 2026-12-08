# frozen_string_literal: true

Redmine::Plugin.register :glance do
  name 'Glance'
  author 'Ottu'
  url 'https://github.com/ottuco/redmine_glance'
  author_url 'https://ottu.com'
  description 'A full-page view of live, per-viewer ticket counts for a team: overview, initiatives and team.'
  version '0.1.0'
  requires_redmine version_or_higher: '6.1.0'
  # One JSON string, edited in a textarea on the settings page (see Glance::Settings).
  settings default: { 'config' => JSON.pretty_generate(Glance::Settings::DEFAULTS) }, partial: 'settings/glance'

  menu :top_menu, :glance, { controller: 'glance', action: 'show' },
       caption: :label_glance, if: proc { User.current.logged? }
end
