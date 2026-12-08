# frozen_string_literal: true

require_relative '../test_helper'

class ScopeTest < Redmine::IntegrationTest
  def setup
    super
    @world = GlanceWorld.build
    @world.configure!
  end

  def overview(params = {})
    get '/glance/api/overview', params: params
    JSON.parse(response.body)
  end

  def test_api_answers_json_not_the_page_shell
    log_user('jsmith', 'jsmith')
    get '/glance/api/overview'

    assert_response :success
    assert_match %r{\Aapplication/json}, response.media_type
    meta = JSON.parse(response.body)['meta']
    assert_equal 7, meta['days']
    assert_equal Date.current.iso8601, meta['today']
    assert_equal({ 'id' => 2, 'name' => 'John Smith', 'admin' => false }, meta['viewer'])
    assert_match(/\A\d{4}-\d\d-\d\dT[\d:]+Z\z/, meta['computed_at'])
    assert_equal Time.iso8601(meta['computed_at']) + 60, Time.iso8601(meta['refresh_after']) # a new payload: no recount yet
  end

  def test_meta_says_how_long_figures_are_kept
    @world.configure!('cache_minutes' => 12)
    log_user('jsmith', 'jsmith')
    get '/glance/api/overview'

    assert_equal 12, JSON.parse(response.body)['meta']['cache_minutes']
  end

  def test_meta_says_how_many_open_tickets_make_a_row_on_the_team_page
    @world.configure!('team_min_open' => 5)
    log_user('jsmith', 'jsmith')
    get '/glance/api/overview'

    assert_equal 5, JSON.parse(response.body)['meta']['team_min_open']
  end

  def test_unknown_api_path_is_not_the_page_shell
    log_user('jsmith', 'jsmith')
    get '/glance/api/nope'

    assert_response :not_found
    assert_no_match(/id="glance"/, response.body)
  end

  def test_anonymous_gets_401_json_from_the_api
    get '/glance/api/overview'

    assert_response :unauthorized
    assert_equal 'unauthorized', JSON.parse(response.body)['error']
  end

  def test_scope_rejects_project_outside_tree
    log_user('admin', 'admin')

    [@world.other_root.identifier, @world.initiatives.identifier, 'no-such-project'].each do |identifier|
      overview('project' => identifier)
      assert_response :not_found, "#{identifier} should not be in scope"
    end
  end

  def test_scope_rejects_project_the_viewer_cannot_open
    log_user(@world.dev.login, GlanceWorld::PASSWORD)
    @world.web.update!(inherit_members: false)
    Member.where(project_id: @world.web.id).destroy_all

    overview('project' => 'web')
    assert_response :not_found

    body = overview('project' => 'api')
    assert_response :success
    assert_equal 'api', body['meta']['project']['identifier']
  end

  # Tickets of the Initiatives project are not the Overview's: they are left out of every number, and a
  # sub-project is its own scope.
  def test_scope_excludes_initiatives_project
    log_user(@world.lead.login, GlanceWorld::PASSWORD)
    @world.ticket(project: @world.eng, status: @world.in_progress)
    @world.ticket(project: @world.api, status: @world.in_progress)
    @world.ticket(project: @world.web, status: @world.in_progress)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.in_progress)

    assert_equal 3, overview['gauges']['open']
    assert_equal 1, overview('project' => 'api')['gauges']['open']
    assert_equal 1, overview('project' => 'web')['gauges']['open']
  end

  def test_scope_skips_archived_projects
    archived = Project.create!(name: 'Old', identifier: 'old', parent: @world.eng, tracker_ids: [@world.task.id],
                               enabled_module_names: %w[issue_tracking], inherit_members: true)
    @world.ticket(project: archived, status: @world.in_progress)
    @world.ticket(status: @world.in_progress)
    archived.reload.archive
    log_user('admin', 'admin')

    body = overview
    assert_equal 1, body['gauges']['open']
    assert_equal ['eng', 'api', 'web'], body['meta']['projects'].map { |p| p['identifier'] }
    overview('project' => 'old')
    assert_response :not_found
  end

  def test_meta_lists_the_nested_projects_the_viewer_can_open
    log_user(@world.lead.login, GlanceWorld::PASSWORD)
    Member.where(project_id: @world.web.id).destroy_all
    @world.web.update!(inherit_members: false)

    projects = overview['meta']['projects']
    assert_equal [['eng', 0], ['api', 1]], projects.map { |p| [Project.find(p['id']).identifier, p['depth']] }
    assert_equal %w[eng api], projects.map { |p| p['identifier'] }, 'the filter sends the identifier back as `project`'
  end

  def test_the_period_is_the_last_days_including_today
    travel_to Time.utc(2026, 12, 8, 12)
    user = @world.dev
    log_user(user.login, GlanceWorld::PASSWORD)
    @world.ticket(status: @world.released, closed_on: Time.utc(2026, 11, 9, 8)) # day 30 of 30
    @world.ticket(status: @world.released, closed_on: Time.utc(2026, 11, 8, 20)) # one day too early
    @world.ticket(status: @world.released, closed_on: Time.utc(2026, 12, 8, 9))

    seven = overview
    thirty = overview('days' => '30')

    assert_equal [7, 30], [seven['meta']['days'], thirty['meta']['days']]
    assert_equal ['2026-12-08'] * 2, [seven['meta']['today'], thirty['meta']['today']]
    assert_equal [1, 2], [seven['closed']['n'], thirty['closed']['n']]
    assert_matches_list(thirty['closed'].transform_keys(&:to_sym), user)
  end

  # Each number is counted by Redmine's own issue query for its link, so it matches the list behind it.
  def test_numbers_match_their_lists
    user = @world.dev
    log_user(user.login, GlanceWorld::PASSWORD)
    now = Time.current
    @world.ticket(status: @world.in_progress, assigned_to: user)
    @world.ticket(project: @world.api, status: @world.in_progress)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.in_progress)
    @world.ticket(project: @world.other_root, status: @world.in_progress)
    @world.ticket(project: @world.web, status: @world.blocked, updated_on: now - 40.days)
    @world.ticket(status: @world.blocked, updated_on: now - 5.days)
    @world.ticket(status: @world.released, closed_on: now - 2.days)
    @world.ticket(project: @world.api, status: @world.released, closed_on: now - 20.days)

    body = overview
    in_progress = body['pipeline'].find { |s| s['label'] == 'In progress' }['now']

    assert_equal [2, 1, 1], [in_progress['n'], body['waiting_stale']['n'], body['closed']['n']]
    [in_progress, body['waiting_stale'], body['closed']].each { |num| assert_matches_list(num.transform_keys(&:to_sym), user) }
  end

  def test_a_link_opens_the_root_list_without_initiatives
    log_user(@world.dev.login, GlanceWorld::PASSWORD)
    url = overview['working']['url']

    assert_match %r{\A/projects/eng/issues\?}, url
    query = Rack::Utils.parse_nested_query(url.split('?', 2).last)
    assert_equal '!', query['op']['subproject_id']
    assert_equal [@world.initiatives.id.to_s], query['v']['subproject_id']
    assert_equal '=', query['op']['status_id']
  end

  def test_without_an_initiatives_project_every_subproject_counts
    @world.configure!('initiatives_project_id' => nil)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.in_progress)
    @world.ticket(project: @world.api, status: @world.in_progress)
    user = @world.dev
    log_user(user.login, GlanceWorld::PASSWORD)

    working = overview['working']

    assert_equal 2, working['n']
    assert_matches_list(working.transform_keys(&:to_sym), user)
    assert_equal '*', Rack::Utils.parse_nested_query(working['url'].split('?', 2).last)['op']['subproject_id']
  end

  def test_viewer_of_a_sub_project_only_gets_counts_but_no_links_or_root_name
    user = @world.outsider
    Member.create!(project: @world.api.reload, principal: user, roles: [@world.member_role])
    @world.ticket(project: @world.api, status: @world.in_progress)
    @world.ticket(project: @world.api, status: @world.blocked)
    @world.ticket(project: @world.web, status: @world.in_progress)
    log_user(user.login, GlanceWorld::PASSWORD)

    body = overview
    meta = body['meta']
    assert_equal({ 'id' => @world.eng.id, 'name' => 'All projects you can open', 'identifier' => '' }, meta['project'])
    assert_equal ['api'], meta['projects'].map { |p| Project.find(p['id']).identifier }

    assert_equal 2, body['gauges']['open']
    assert_equal({ 'n' => 1, 'url' => nil, 'exact' => true }, body['working'])
    assert_equal({ 'n' => 1, 'url' => nil, 'exact' => true }, body['waiting'])
  end

  def test_viewer_of_the_root_gets_links_and_its_name
    log_user(@world.dev.login, GlanceWorld::PASSWORD)
    body = overview

    assert_equal({ 'id' => @world.eng.id, 'name' => 'Engineering', 'identifier' => 'eng' }, body['meta']['project'])
    assert_match %r{\A/projects/eng/issues\?}, body['working']['url']
  end

  def test_viewer_who_can_open_nothing_counts_zero
    @world.ticket(status: @world.in_progress)
    log_user(@world.outsider.login, GlanceWorld::PASSWORD)
    body = overview

    assert_equal 0, body['gauges']['open']
    assert_equal({ 'n' => 0, 'url' => nil, 'exact' => true }, body['working'])
    assert_empty body['trackers']
  end

  # Redmine's own visibility applies: a viewer who may only see their own tickets counts those.
  def test_counts_are_those_of_the_viewer
    user = @world.own_only
    @world.ticket(status: @world.in_progress, assigned_to: user)
    @world.ticket(status: @world.in_progress)
    log_user(user.login, GlanceWorld::PASSWORD)
    body = overview

    assert_equal 1, body['gauges']['open']
    assert_equal 1, body['working']['n']
    assert_matches_list(body['working'].transform_keys(&:to_sym), user)
  end

  def test_period_follows_viewer_time_zone
    user = @world.dev
    user.pref.update!(time_zone: 'Africa/Nairobi')
    log_user(user.login, GlanceWorld::PASSWORD)
    # 01:30 on the 9th in Nairobi; ">t- 6" starts on the 3rd, 21:00 UTC on the 2nd
    travel_to Time.utc(2026, 12, 8, 22, 30)
    @world.ticket(status: @world.released, closed_on: Time.utc(2026, 12, 2, 21, 30))
    @world.ticket(status: @world.released, closed_on: Time.utc(2026, 12, 2, 20, 30))

    body = overview

    assert_equal '2026-12-09', body['meta']['today']
    assert_equal 1, body['closed']['n']
    assert_matches_list(body['closed'].transform_keys(&:to_sym), user)
    assert_equal '2026-12-07', body['weeks'].last['start'] # Monday
  end

  def test_period_for_a_viewer_without_time_zone_uses_the_server_day
    user = @world.dev
    travel_to Time.utc(2026, 12, 8, 22, 30)
    log_user(user.login, GlanceWorld::PASSWORD)
    noon = Time.utc(user.today.year, user.today.month, user.today.day, 12)
    @world.ticket(status: @world.released, closed_on: noon - 6.days)
    @world.ticket(status: @world.released, closed_on: noon - 7.days)

    body = overview

    assert_equal user.today.iso8601, body['meta']['today']
    assert_equal 1, body['closed']['n']
    assert_matches_list(body['closed'].transform_keys(&:to_sym), user)
  end

  # A bucket with no status on this install is zero with no list; it must not fall back to counting every ticket.
  def test_a_bucket_with_no_status_counts_zero_and_has_no_list
    @world.ticket(status: @world.on_hold)
    @world.ticket(status: @world.in_progress)
    @world.configure!('buckets' => { @world.new.id.to_s => 'new', @world.in_progress.id.to_s => 'working' })
    log_user(@world.dev.login, GlanceWorld::PASSWORD)

    body = overview

    assert_equal({ 'n' => 0, 'url' => nil, 'exact' => true }, body['hold'])
    assert_equal({ 'n' => 0, 'url' => nil, 'exact' => true }, body['waiting'])
    assert_equal 1, body['trackers'].first['counts']['other']
  end
end
