# frozen_string_literal: true

require_relative '../test_helper'

class SettingsTest < Redmine::IntegrationTest
  def setup
    super
    @world = GlanceWorld.build
  end

  def test_settings_ready_only_when_root_and_buckets_set
    log_user('jsmith', 'jsmith')

    get '/glance/api/overview'
    assert_response :service_unavailable
    assert_equal({ 'error' => 'not_configured' }, JSON.parse(response.body))

    @world.configure!
    get '/glance/api/overview'
    assert_response :success
    assert_equal @world.eng.id, JSON.parse(response.body)['meta']['project']['id']
  end

  def test_each_required_key_is_needed
    log_user('jsmith', 'jsmith')

    [{ 'root_project_id' => nil }, { 'root_project_id' => 999_999 }, { 'buckets' => {} },
     { 'buckets' => { '999999' => 'working' } }].each do |override|
      @world.configure!(override)
      get '/glance/api/overview'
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
    @world.ticket(status: @world.in_progress)

    log_user('admin', 'admin')
    get '/glance/api/overview'
    assert_response :success
    body = JSON.parse(response.body)
    warnings = body['meta']['warnings']
    assert_equal 2, warnings.size
    assert(warnings.any? { |w| w.include?(gone.to_s) }, 'the deleted status is not named')
    assert(warnings.any? { |w| w.include?(missing_group.to_s) }, 'the missing group is not named')
    # the rest of the settings still count
    assert_equal 1, body['working']['n']
    assert_equal [['devs', 1], ['other', 0]], body['roles'].map { |r| [r['key'], r['people']] }

    reset!
    log_user('jsmith', 'jsmith')
    get '/glance/api/overview'
    assert_response :success
    assert_equal [], JSON.parse(response.body)['meta']['warnings']
  end

  # `other` and `everyone` are the keys of the Other row and the all-roles row, so a role cannot use them.
  def test_reserved_role_keys_are_skipped_and_warned
    @world.configure!(
      'roles' => [
        { 'key' => 'other', 'label' => 'Others', 'group_ids' => [@world.qa.id], 'position' => 1 },
        { 'key' => 'everyone', 'label' => 'All of them', 'group_ids' => [@world.ops.id], 'position' => 2 },
        { 'key' => 'devs', 'label' => 'Developers', 'group_ids' => [@world.devs.id], 'position' => 3 }
      ]
    )
    log_user('admin', 'admin')

    get '/glance/api/team'
    assert_response :success
    body = JSON.parse(response.body)
    assert_equal %w[devs other], body['roles'].map { |r| r['key'] }
    assert_equal 'Other', body['roles'].last['label']
    assert_equal 'Everyone', body['everyone']['label']
    assert_equal 2, body['meta']['warnings'].size
    assert_match(/other.*reserved/, body['meta']['warnings'].first)
    assert_match(/everyone.*reserved/, body['meta']['warnings'].last)

    get '/settings/plugin/glance'
    assert_select '.glance-warnings li', text: /everyone.*reserved/
  end

  def test_settings_page_shows_parse_errors
    log_user('admin', 'admin')
    post '/settings/plugin/glance', params: { settings: { config: '{not json' } }
    get '/settings/plugin/glance'

    assert_response :success
    assert_select '.glance-errors li', text: /not valid JSON/
    assert_select 'textarea[name="settings[config]"]', text: /\{not json/

    get '/glance/api/overview'
    assert_response :service_unavailable
    assert_equal 'not_configured', JSON.parse(response.body)['error']

    post '/settings/plugin/glance', params: { settings: { config: JSON.pretty_generate(@world.config) } }
    get '/settings/plugin/glance'
    assert_select '.glance-errors', 0
    get '/glance/api/overview'
    assert_response :success
  end

  def test_settings_page_lists_warnings
    @world.configure!('urgent_priority_ids' => [777_777])
    log_user('admin', 'admin')
    get '/settings/plugin/glance'

    assert_select '.glance-errors', 0
    assert_select '.glance-warnings li', text: /777777/
  end
end
