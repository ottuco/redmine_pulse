# frozen_string_literal: true

require_relative '../test_helper'

class GlanceSettingsTest < Redmine::IntegrationTest
  def test_default_config_is_the_full_settings_block
    config = JSON.parse(Setting.plugin_glance['config'])

    assert_equal 5, config['cache_minutes']
    assert_equal 3, config['team_min_open']
    assert_equal({ 'healthy' => 'Healthy', 'at_risk' => 'At Risk', 'critical' => 'Critical' }, config['health_values'])
    assert_equal %w[
      root_project_id initiatives_project_id buckets pipeline released_status_id finished_status_ids
      security_tracker_id urgent_priority_ids roles initiative_fields initiative_groups
      initiative_active_status_ids health_values cache_minutes team_min_open
    ].sort, config.keys.sort
  end
end
