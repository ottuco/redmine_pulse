# frozen_string_literal: true

module Pulse
  # The plugin's settings: one JSON string in Setting.plugin_pulse['config'] (see the settings page).
  module Settings
    DEFAULTS = {
      'root_project_id' => nil,
      'initiatives_project_id' => nil,
      'buckets' => {},
      'pipeline' => [],
      'released_status_id' => nil,
      'finished_status_ids' => [],
      'security_tracker_id' => nil,
      'urgent_priority_ids' => [],
      'roles' => [],
      'initiative_fields' => {},
      'initiative_groups' => [],
      'initiative_active_status_ids' => [],
      'health_values' => { 'healthy' => 'Healthy', 'at_risk' => 'At Risk', 'critical' => 'Critical' },
      'cache_minutes' => 5,
      'team_min_open' => 3
    }.freeze
  end
end
