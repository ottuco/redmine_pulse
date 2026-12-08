# frozen_string_literal: true

require_relative '../test_helper'

# The per-viewer cache and the rate-limited recount behind the three JSON endpoints.
class CacheTest < Redmine::IntegrationTest
  def setup
    super
    @world = GlanceWorld.build
    @world.configure!
    # the test environment has no cache store; give the app a real one, as production has
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @log = StringIO.new
    @original_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(@log)
  end

  def teardown
    Rails.cache = @original_cache
    Rails.logger = @original_logger
    super
  end

  def login(user = @world.dev)
    log_user(user.login, GlanceWorld::PASSWORD)
    user
  end

  def api(page, params = {})
    get "/glance/api/#{page}", params: params
    assert_response :success
    JSON.parse(response.body)
  end

  def open_tickets(body)
    body['gauges']['open']
  end

  # The keys the store holds (a MemoryStore keeps them in @data): a key that changes with the day or the
  # settings would leave an entry nobody reads again, which a FileStore never deletes.
  def stored_keys
    Rails.cache.instance_variable_get(:@data).keys
  end

  def computed_lines
    @log.string.lines.grep(/glance: \w+ computed in/)
  end

  def test_second_request_is_served_from_cache
    @world.ticket
    login
    first = api(:overview)
    @world.ticket # a new ticket between the two requests
    second = api(:overview)

    assert_equal 1, open_tickets(first)
    assert_equal 1, open_tickets(second)
    assert_equal first['meta']['computed_at'], second['meta']['computed_at']
    assert_equal first, second.merge('meta' => second['meta'].merge('refresh_after' => first['meta']['refresh_after']))
  end

  def test_every_page_is_cached_on_its_own
    @world.ticket
    login
    pages = %w[overview initiatives team]
    first = pages.to_h { |page| [page, api(page)['meta']['computed_at']] }
    travel 2.seconds
    @world.ticket
    pages.each { |page| assert_equal first[page], api(page)['meta']['computed_at'], page }

    assert_equal 3, computed_lines.size
  end

  def test_period_and_project_are_part_of_the_entry
    @world.ticket(project: @world.api)
    login
    week = api(:overview)
    month = api(:overview, days: 30)
    one_project = api(:overview, project: 'api')
    @world.ticket(project: @world.web)

    assert_equal 7, week['meta']['days']
    assert_equal 30, month['meta']['days']
    assert_equal 'api', one_project['meta']['project']['identifier']
    assert_equal 1, open_tickets(api(:overview, project: 'api'))
    assert_equal 1, open_tickets(api(:overview, days: 7))
    assert_equal 3, computed_lines.size
  end

  def test_meta_says_when_a_recount_is_allowed
    login
    first = api(:overview)['meta']
    computed_at = Time.iso8601(first['computed_at'])

    assert_in_delta computed_at + 60, Time.iso8601(first['refresh_after']), 1
    travel 61.seconds

    assert_nil api(:overview)['meta']['refresh_after']
    assert_equal first['computed_at'], api(:overview)['meta']['computed_at']
  end

  def test_refresh_is_rate_limited
    @world.ticket
    login
    first = api(:overview)
    @world.ticket
    travel 30.seconds
    too_soon = api(:overview, refresh: 1)

    assert_equal 1, open_tickets(too_soon)
    assert_equal first['meta']['computed_at'], too_soon['meta']['computed_at']
    assert_equal first['meta']['refresh_after'], too_soon['meta']['refresh_after']
    travel 31.seconds
    fresh = api(:overview, refresh: 1)

    assert_equal 2, open_tickets(fresh)
    assert_operator Time.iso8601(fresh['meta']['computed_at']), :>, Time.iso8601(first['meta']['computed_at'])
    assert_in_delta Time.iso8601(fresh['meta']['computed_at']) + 60, Time.iso8601(fresh['meta']['refresh_after']), 1
    assert_equal 2, computed_lines.size
  end

  def test_refresh_is_limited_per_page
    login
    api(:overview)
    travel 30.seconds

    assert_equal 1, computed_lines.size
    api(:team, refresh: 1) # another page has its own clock

    assert_equal 2, computed_lines.size
    api(:team, refresh: 1)

    assert_equal 2, computed_lines.size
  end

  def test_an_entry_expires_after_cache_minutes
    @world.configure!('cache_minutes' => 2)
    @world.ticket
    login
    first = api(:overview)
    @world.ticket
    travel 119.seconds

    assert_equal 1, open_tickets(api(:overview))
    travel 2.seconds
    later = api(:overview)

    assert_equal 2, open_tickets(later)
    assert_not_equal first['meta']['computed_at'], later['meta']['computed_at']
  end

  def test_entries_are_per_viewer
    @world.ticket
    private_ticket = @world.ticket(project: @world.api)
    @world.api.update!(inherit_members: false) # the developer cannot open api
    log_user('admin', 'admin')

    assert_equal 2, open_tickets(api(:overview))
    reset!
    login(@world.dev)

    assert_equal 1, open_tickets(api(:overview))
    reset!
    log_user('admin', 'admin')

    assert_equal 2, open_tickets(api(:overview))
    assert_equal 2, computed_lines.size, "ticket #{private_ticket.id}"
  end

  def test_changing_the_settings_invalidates_every_entry
    login
    before = api(:overview)
    assert_equal 'In progress', before['pipeline'][1]['label']
    @world.configure!('pipeline' => [{ 'label' => 'Started', 'status_ids' => [@world.in_progress.id] }])
    after = api(:overview)

    assert_equal ['Started', 'Released'], after['pipeline'].map { |s| s['label'] }
    assert_equal 2, computed_lines.size
    assert_equal 1, stored_keys.size, 'the new entry replaces the old one under the same key'
  end

  def test_a_new_day_for_the_viewer_is_a_new_entry
    @world.dev.pref.update!(time_zone: 'UTC')
    travel_to Time.utc(2026, 12, 8, 23, 58)
    login
    before = api(:overview)
    travel 4.minutes # 00:02 on the 9th, inside the five minutes
    after = api(:overview)

    assert_equal '2026-12-08', before['meta']['today']
    assert_equal '2026-12-09', after['meta']['today']
    assert_equal 2, computed_lines.size
    assert_equal 1, stored_keys.size, 'the new day replaces the old entry under the same key'
  end

  def test_an_entry_made_by_another_plugin_version_is_recomputed
    @world.ticket
    login
    first = api(:overview)
    key = stored_keys.sole
    Rails.cache.write(key, Rails.cache.read(key).merge(version: '0.0.0-old'))
    @world.ticket
    second = api(:overview)

    assert_equal 1, open_tickets(first)
    assert_equal 2, open_tickets(second)
    assert_equal 2, computed_lines.size
    assert_equal [key], stored_keys
    assert_equal 2, open_tickets(api(:overview)), 'the recomputed entry is served again'
    assert_equal 2, computed_lines.size
  end

  def test_one_entry_per_viewer_page_and_params_however_many_days_pass
    login
    3.times do
      api(:overview)
      api(:team)
      api(:overview, days: 30)
      travel_to Time.current + 1.day
    end

    assert_equal 3, stored_keys.size
  end

  def test_the_time_zone_of_the_viewer_is_part_of_the_entry
    @world.dev.pref.update!(time_zone: 'UTC')
    travel_to Time.utc(2026, 12, 8, 22, 30)
    login
    assert_equal '2026-12-08', api(:overview)['meta']['today']
    @world.dev.pref.update!(time_zone: 'Africa/Nairobi') # 01:30 on the 9th there

    assert_equal '2026-12-09', api(:overview)['meta']['today']
  end

  def test_computing_is_logged_once_per_compute
    login
    api(:overview)
    api(:overview)

    assert_equal 1, computed_lines.size
    assert_match(/\Aglance: overview computed in \d+ ms for user #{@world.dev.id}$/, computed_lines.first.sub(/\A.*?(glance:)/m, '\1'))
  end

  def test_a_failed_request_is_not_cached
    login
    get '/glance/api/overview', params: { project: 'nowhere' }

    assert_response :not_found
    assert_empty computed_lines
  end
end
