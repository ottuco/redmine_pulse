# frozen_string_literal: true

require_relative '../test_helper'

class SettingsTest < Redmine::IntegrationTest
  def setup
    super
    @world = PulseWorld.build
  end

  def test_settings_ready_only_when_root_and_buckets_set
    log_user('jsmith', 'jsmith')

    get '/pulse/api/overview'
    assert_response :service_unavailable
    assert_equal({ 'error' => 'not_configured' }, JSON.parse(response.body))

    @world.configure!
    get '/pulse/api/overview'
    assert_response :success
    assert_equal @world.eng.identifier, JSON.parse(response.body)['meta']['project']['identifier']
  end

  def test_each_required_key_is_needed
    log_user('jsmith', 'jsmith')

    [{ 'root_project_id' => nil }, { 'root_project_id' => 999_999 }, { 'buckets' => {} },
     { 'buckets' => { '999999' => 'working' } }].each do |override|
      @world.configure!(override)
      get '/pulse/api/overview'
      assert_response :service_unavailable, "settings #{override} should not be ready"
    end
  end

  def test_unknown_ids_are_skipped_and_warned
    gone = 999_999
    missing_group = 888_888
    @world.configure!(
      'buckets' => @world.config['buckets'].merge(gone.to_s => 'working'),
      'roles' => [{ 'key' => 'devs', 'label' => 'Developers', 'group_ids' => [@world.devs.id, missing_group], 'position' => 1 }]
    )

    settings = Pulse::Settings.current
    assert settings.ready?
    assert_equal :other, settings.bucket_for(gone)
    assert_equal :working, settings.bucket_for(@world.in_progress.id)
    assert_equal :working, settings.buckets[@world.in_progress.id]
    assert_equal [@world.devs.id], settings.roles.first[:group_ids]
    assert(settings.warnings.any? { |w| w.include?(gone.to_s) }, 'the deleted status is not named')
    assert(settings.warnings.any? { |w| w.include?(missing_group.to_s) }, 'the missing group is not named')

    log_user('admin', 'admin')
    get '/pulse/api/overview'
    assert_response :success
    assert_equal settings.warnings, JSON.parse(response.body)['meta']['warnings']

    reset!
    log_user('jsmith', 'jsmith')
    get '/pulse/api/overview'
    assert_response :success
    assert_equal [], JSON.parse(response.body)['meta']['warnings']
  end

  def test_unmapped_open_status_falls_into_other
    @world.configure!
    settings = Pulse::Settings.current

    assert_equal :other, settings.bucket_for(@world.rejected.id)
    assert_equal [@world.on_hold.id], settings.statuses_in(:hold)
    assert_equal [@world.feedback.id, @world.blocked.id].sort, settings.statuses_in(:waiting).sort
    assert_equal ['In progress', 'In review'], settings.pipeline.map { |s| s[:label] }.values_at(1, 2)
  end

  def test_settings_page_shows_parse_errors
    log_user('admin', 'admin')
    post '/settings/plugin/pulse', params: { settings: { config: '{not json' } }
    get '/settings/plugin/pulse'

    assert_response :success
    assert_select '.pulse-errors li', text: /not valid JSON/
    assert_select 'textarea[name="settings[config]"]', text: /\{not json/

    get '/pulse/api/overview'
    assert_response :service_unavailable
    assert_equal 'not_configured', JSON.parse(response.body)['error']

    post '/settings/plugin/pulse', params: { settings: { config: JSON.pretty_generate(@world.config) } }
    get '/settings/plugin/pulse'
    assert_select '.pulse-errors', 0
    get '/pulse/api/overview'
    assert_response :success
  end

  def test_settings_page_lists_warnings
    @world.configure!('urgent_priority_ids' => [777_777])
    log_user('admin', 'admin')
    get '/settings/plugin/pulse'

    assert_select '.pulse-errors', 0
    assert_select '.pulse-warnings li', text: /777777/
  end
end
