# frozen_string_literal: true

require_relative '../test_helper'

class ScopeTest < Redmine::IntegrationTest
  def setup
    super
    @world = PulseWorld.build
    @world.configure!
  end

  def overview(params = {})
    get '/pulse/api/overview', params: params
    JSON.parse(response.body)
  end

  def test_api_answers_json_not_the_page_shell
    log_user('jsmith', 'jsmith')
    get '/pulse/api/overview'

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
    get '/pulse/api/overview'

    assert_equal 12, JSON.parse(response.body)['meta']['cache_minutes']
  end

  def test_meta_says_how_many_open_tickets_make_a_row_on_the_team_page
    @world.configure!('team_min_open' => 5)
    log_user('jsmith', 'jsmith')
    get '/pulse/api/overview'

    assert_equal 5, JSON.parse(response.body)['meta']['team_min_open']
  end

  def test_unknown_api_path_is_not_the_page_shell
    log_user('jsmith', 'jsmith')
    get '/pulse/api/nope'

    assert_response :not_found
    assert_no_match(/id="pulse"/, response.body)
  end

  def test_anonymous_gets_401_json_from_the_api
    get '/pulse/api/overview'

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
    log_user(@world.dev.login, PulseWorld::PASSWORD)
    @world.web.update!(inherit_members: false)
    Member.where(project_id: @world.web.id).destroy_all

    overview('project' => 'web')
    assert_response :not_found

    body = overview('project' => 'api')
    assert_response :success
    assert_equal 'api', body['meta']['project']['identifier']
  end

  def test_scope_excludes_initiatives_project
    scope = Pulse::Scope.new(user: @world.lead)

    assert_equal [@world.eng.id, @world.api.id, @world.web.id].sort, scope.project_ids.sort
    assert_not_includes scope.project_ids, @world.initiatives.id
    assert_equal [@world.api.id], Pulse::Scope.new(user: @world.lead, project_identifier: 'api').project_ids
  end

  def test_scope_skips_archived_projects
    archived = Project.create!(name: 'Old', identifier: 'old', parent: @world.eng, tracker_ids: [@world.task.id])
    archived.archive

    assert_not_includes Pulse::Scope.new(user: @world.lead).project_ids, archived.id
    log_user('admin', 'admin')
    overview('project' => 'old')
    assert_response :not_found
  end

  def test_meta_lists_the_nested_projects_the_viewer_can_open
    log_user(@world.lead.login, PulseWorld::PASSWORD)
    Member.where(project_id: @world.web.id).destroy_all
    @world.web.update!(inherit_members: false)

    projects = overview['meta']['projects']
    assert_equal [['eng', 0], ['api', 1]], projects.map { |p| [Project.find(p['id']).identifier, p['depth']] }
    assert_equal %w[eng api], projects.map { |p| p['identifier'] }, 'the filter sends the identifier back as `project`'
  end

  def test_scope_dates_follow_days
    travel_to Time.utc(2026, 12, 8, 12)
    scope = Pulse::Scope.new(user: @world.dev, days: 30)

    assert_equal Date.new(2026, 12, 8), scope.today
    assert_equal Date.new(2026, 11, 9), scope.from
  end

  def test_filter_count_matches_its_list
    user = @world.dev
    log_user(user.login, PulseWorld::PASSWORD)
    now = Time.current
    @world.ticket(status: @world.in_progress, assigned_to: user)
    @world.ticket(project: @world.api, status: @world.in_progress)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.in_progress)
    @world.ticket(project: @world.other_root, status: @world.in_progress)
    @world.ticket(project: @world.web, status: @world.blocked, updated_on: now - 40.days)
    @world.ticket(status: @world.blocked, updated_on: now - 5.days)
    @world.ticket(status: @world.released, closed_on: now - 2.days)
    @world.ticket(project: @world.api, status: @world.released, closed_on: now - 20.days)

    scope = Pulse::Scope.new(user: user)
    cases = [
      [{ 'status_id' => ['=', [@world.in_progress.id]] }, 2],
      [{ 'updated_on' => ['<t-', ['30']] }, 1],
      [{ 'closed_on' => ['>t-', [6]] }, 1]
    ]
    cases.each do |filters, expected|
      filter = Pulse::Filter.new(scope, filters)
      assert_equal expected, filter.count, "count of #{filters}"
      assert_matches_list(filter.num, user)
    end
  end

  def test_filter_url_opens_the_root_list_without_initiatives
    scope = Pulse::Scope.new(user: @world.dev)
    url = Pulse::Filter.new(scope, 'status_id' => ['o']).url

    assert_match %r{\A/projects/eng/issues\?}, url
    query = Rack::Utils.parse_nested_query(url.split('?', 2).last)
    assert_equal '!', query['op']['subproject_id']
    assert_equal [@world.initiatives.id.to_s], query['v']['subproject_id']
    assert_equal 'o', query['op']['status_id']
  end

  def test_filter_without_initiatives_project_includes_all_subprojects
    @world.configure!('initiatives_project_id' => nil)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.in_progress)
    @world.ticket(project: @world.api, status: @world.in_progress)
    user = @world.dev
    log_user(user.login, PulseWorld::PASSWORD)

    filter = Pulse::Filter.new(Pulse::Scope.new(user: user), 'status_id' => ['o'])
    assert_equal 2, filter.count
    assert_matches_list(filter.num, user)
  end

  def test_filter_counts_by_group
    user = @world.dev
    @world.ticket(status: @world.in_progress, assigned_to: user)
    @world.ticket(project: @world.api, status: @world.in_progress, tracker: @world.bug)
    @world.ticket(status: @world.blocked, assigned_to: user)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.in_progress)
    filter = Pulse::Filter.new(Pulse::Scope.new(user: user), 'status_id' => ['o'])

    assert_equal({ @world.in_progress.id => 2, @world.blocked.id => 1 }, filter.count_by('status'))
    assert_equal({ @world.task.id => 2, @world.bug.id => 1 }, filter.count_by('tracker'))
    assert_equal({ user.id => 2, nil => 1 }, filter.count_by('assigned_to'))
    assert_raises(ArgumentError) { filter.count_by('project') }
  end

  def test_viewer_of_a_sub_project_only_gets_counts_but_no_links_or_root_name
    user = @world.outsider
    Member.create!(project: @world.api.reload, principal: user, roles: [@world.member_role])
    @world.ticket(project: @world.api, status: @world.in_progress)
    @world.ticket(project: @world.api, status: @world.blocked)
    @world.ticket(project: @world.web, status: @world.in_progress)
    log_user(user.login, PulseWorld::PASSWORD)

    meta = overview['meta']
    assert_equal({ 'id' => @world.eng.id, 'name' => 'All projects you can open', 'identifier' => '' }, meta['project'])
    assert_equal ['api'], meta['projects'].map { |p| Project.find(p['id']).identifier }

    filter = Pulse::Filter.new(Pulse::Scope.new(user: user), 'status_id' => ['o'])
    assert_equal 2, filter.count
    assert_equal({ n: 2, url: nil, exact: true }, filter.num)
    assert_nil Pulse::Filter.new(Pulse::Scope.new(user: user), 'status_id' => ['c']).url
  end

  def test_viewer_of_the_root_gets_links_and_its_name
    log_user(@world.dev.login, PulseWorld::PASSWORD)

    assert_equal({ 'id' => @world.eng.id, 'name' => 'Engineering', 'identifier' => 'eng' }, overview['meta']['project'])
    assert_match %r{\A/projects/eng/issues\?}, Pulse::Filter.new(Pulse::Scope.new(user: @world.dev), 'status_id' => ['o']).num[:url]
  end

  def test_viewer_who_can_open_nothing_counts_zero
    @world.ticket(status: @world.in_progress)
    filter = Pulse::Filter.new(Pulse::Scope.new(user: @world.outsider), 'status_id' => ['o'])

    assert_equal 0, filter.count
    assert_equal({}, filter.count_by('status'))
    assert_equal 0, filter.num[:n]
  end

  def test_filter_counts_as_the_scope_viewer_whoever_is_current
    @world.ticket(status: @world.in_progress, assigned_to: @world.own_only)
    @world.ticket(status: @world.in_progress)
    User.current = User.anonymous
    filter = Pulse::Filter.new(Pulse::Scope.new(user: @world.own_only), 'status_id' => ['o'])

    assert_equal 1, filter.count
    assert_equal User.anonymous, User.current
  end

  def test_period_follows_viewer_time_zone
    user = @world.dev
    user.pref.update!(time_zone: 'Asia/Kuwait')
    log_user(user.login, PulseWorld::PASSWORD)
    # 01:30 on the 9th in Kuwait; ">t- 6" starts on the 3rd, 21:00 UTC on the 2nd
    travel_to Time.utc(2026, 12, 8, 22, 30)
    inside = @world.ticket(status: @world.released, closed_on: Time.utc(2026, 12, 2, 21, 30))
    @world.ticket(status: @world.released, closed_on: Time.utc(2026, 12, 2, 20, 30))

    scope = Pulse::Scope.new(user: user, days: 7)
    assert_equal Date.new(2026, 12, 9), scope.today
    assert_equal Date.new(2026, 12, 3), scope.from
    assert_equal Time.utc(2026, 12, 2, 21), scope.from_time
    assert_equal Time.utc(2026, 12, 9, 21), scope.to_time

    filter = Pulse::Filter.new(scope, 'closed_on' => ['>t-', [scope.days - 1]])
    assert_equal 1, filter.count
    assert_equal [inside.id], Issue.where(project_id: @world.eng.id, closed_on: scope.from_time...scope.to_time).pluck(:id)
    assert_matches_list(filter.num, user)
  end

  def test_period_for_a_viewer_without_time_zone_uses_the_server_day
    user = @world.dev
    travel_to Time.utc(2026, 12, 8, 22, 30)
    scope = Pulse::Scope.new(user: user, days: 7)

    assert_equal user.today, scope.today
    assert_equal user.today - 6, scope.from
  end

  def test_filter_with_an_empty_value_list_is_zero_without_a_query
    @world.ticket(status: @world.on_hold)
    @world.configure!('buckets' => { @world.new.id.to_s => 'new' }) # no hold status on this install
    scope = Pulse::Scope.new(user: @world.dev)
    hold = Pulse::Filter.new(scope, 'status_id' => ['=', scope.settings.statuses_in(:hold)])
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == 'SCHEMA' }

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
      assert_equal 0, hold.count
      assert_equal({}, hold.count_by('status'))
      assert_equal({ n: 0, url: nil, exact: true }, hold.num)
      assert_equal({ n: 0, url: nil, exact: false }, hold.num(exact: false))
      assert_nil hold.url
    end
    assert_empty queries
    assert_equal 1, Pulse::Filter.new(scope, 'status_id' => ['=', [@world.on_hold.id]]).count
  end

  def test_filter_num_takes_a_count_known_already
    scope = Pulse::Scope.new(user: @world.dev)
    num = Pulse::Filter.new(scope, 'status_id' => ['=', [@world.done.id]]).num(7, exact: false)

    assert_equal 7, num[:n]
    assert_equal false, num[:exact]
    assert_match %r{status_id}, num[:url]
  end

  def test_scope_keeps_the_settings_it_is_given
    settings = Pulse::Settings.current

    assert_same settings, Pulse::Scope.new(user: @world.dev, settings: settings).settings
    assert_equal @world.eng.id, Pulse::Scope.new(user: @world.dev).settings.root_project_id
  end
end
