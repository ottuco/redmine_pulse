# frozen_string_literal: true

require_relative '../test_helper'

# The roles, finished credit and people of /pulse/api/team, over a small known company.
class TeamApiTest < Redmine::IntegrationTest
  def setup
    super
    @world = PulseWorld.build
    @world.configure!
    @now = Time.current
  end

  # n open tickets of a status, assigned to `user` whoever may be assigned in the project (so non-members and
  # groups work too).
  def tickets(user, count = 1, status: @world.in_progress, **attrs)
    Array.new(count) do
      issue = @world.ticket(status: status, **attrs)
      Issue.where(id: issue.id).update_all(assigned_to_id: user.id)
      issue.reload
    end
  end

  # One journal at `at`: a status change, an assignee change, or both.
  def change(issue, at:, status: nil, assigned_to: nil, by: @world.support)
    previous = User.current
    User.current = by
    issue = Issue.find(issue.id)
    issue.init_journal(by)
    issue.status = status if status
    issue.assigned_to = assigned_to if assigned_to
    issue.save!(validate: false)
    Journal.where(id: issue.current_journal.id).update_all(created_on: at)
    issue
  ensure
    User.current = previous
  end

  def login(user = @world.lead)
    log_user(user.login, PulseWorld::PASSWORD)
    user
  end

  def team(params = {})
    get '/pulse/api/team', params: params
    assert_response :success
    JSON.parse(response.body)
  end

  def row(body, key)
    body['roles'].find { |r| r['key'] == key }
  end

  def person(body, user)
    body['people'].find { |p| p['id'] == user.id }
  end

  def num(hash)
    hash.transform_keys(&:to_sym)
  end

  def test_role_first_match
    @world.devs.users << @world.devops # in ops and in devs: the first role in the settings' order wins
    roles = Pulse::Roles.new(Pulse::Settings.current)

    assert_equal 'ops', roles.role_of(@world.devops.id)
    assert_equal 'devs', roles.role_of(@world.dev.id)
    assert_equal 'leads', roles.role_of(@world.lead.id)
    assert_equal 'other', roles.role_of(@world.outsider.id)
    assert_equal 'Developers', roles.label('devs')
    assert_equal 'Other', roles.label('other')
    assert_equal [@world.devops.id], roles.user_ids('ops')
    assert_equal [@world.dev.id], roles.user_ids('devs')
    assert_includes roles.user_ids('other'), @world.outsider.id
    assert_not_includes roles.user_ids('other'), @world.devops.id
  end

  def test_roles_are_listed_by_position_with_other_last
    login
    assert_equal %w[leads ops qa csd pms devs other], team['roles'].map { |r| r['key'] }

    swapped = @world.config['roles'].map { |r| r['key'] == 'devs' ? r.merge('position' => 0) : r }
    @world.configure!('roles' => swapped)
    body = team

    assert_equal %w[devs leads ops qa csd pms other], body['roles'].map { |r| r['key'] }
    assert_equal 'Other', body['roles'].last['label']
    assert_equal %w[Developers Leads DevOps QA Support PMs Other], body['roles'].map { |r| r['label'] }
  end

  def test_role_rows_count_their_people_and_link_to_their_list
    @world.devs.users << @world.devops
    tickets(@world.devops, 2, status: @world.in_progress)
    tickets(@world.devops, 1, status: @world.feedback)
    tickets(@world.dev, 1, status: @world.new)
    tickets(@world.tester, 2, status: @world.on_hold)
    tickets(@world.own_only, 2, status: @world.in_review)
    tickets(@world.dev, 1, status: @world.released, closed_on: @now) # closed: not an open ticket
    user = login
    body = team

    assert_equal 1, row(body, 'ops')['people']
    assert_equal({ 'working' => 2, 'waiting' => 1, 'done' => 0, 'new' => 0, 'hold' => 0, 'other' => 0 }, row(body, 'ops')['counts'])
    assert_equal 3, row(body, 'ops')['total']['n']
    assert_equal 1, row(body, 'devs')['counts']['new']
    assert_equal 2, row(body, 'qa')['counts']['hold']
    assert_equal 2, row(body, 'other')['counts']['working']
    assert_equal 8, body['roles'].sum { |r| r['total']['n'] }
    body['roles'].each { |r| assert_matches_list(num(r['total']), user, r['key']) if r['total']['n'].positive? }
    # the list names the role's people one by one as assignees
    assert_includes row(body, 'ops')['total']['url'], 'assigned_to_id'
    assert_includes row(body, 'ops')['total']['url'], @world.devops.id.to_s
    assert_not_includes row(body, 'ops')['total']['url'], @world.dev.id.to_s
  end

  def test_people_in_no_role_group_are_other_and_counted_as_unmapped
    login
    body = team
    roles = Pulse::Roles.new(Pulse::Settings.current)
    grouped = [@world.dev, @world.tester, @world.devops, @world.support, @world.pm, @world.lead].map(&:id)
    expected = User.active.where.not(id: grouped).count

    assert_equal expected, body['unmapped']
    assert_equal expected, row(body, 'other')['people']
    assert_equal expected, roles.user_ids('other').size
  end

  def test_finished_credits_assignee_at_done
    a = @world.dev
    b = @world.pm
    ticket = tickets(a, 1, status: @world.in_review).first
    change(ticket, at: @now - 2.hours, status: @world.done)
    change(ticket, at: @now - 1.hour, status: @world.released, assigned_to: b)
    rejected = tickets(a, 1, status: @world.in_review).first
    change(rejected, at: @now - 1.hour, status: @world.rejected)
    login
    body = team

    assert_equal 1, row(body, 'devs')['finished']
    assert_equal 0, row(body, 'pms')['finished']
    assert_equal({ a.id => 1 }, Pulse::History.new(Pulse::Scope.new(user: @world.lead)).finished)
  end

  def test_finished_rules
    history = -> { Pulse::History.new(Pulse::Scope.new(user: @world.lead)).finished }
    # reassigned before it was Done: the assignee then
    early = tickets(@world.dev, 1, status: @world.in_progress).first
    change(early, at: @now - 3.hours, assigned_to: @world.tester)
    change(early, at: @now - 2.hours, status: @world.done)
    # the same journal sets the assignee and the status: the new assignee
    same = tickets(@world.dev, 1, status: @world.in_progress).first
    change(same, at: @now - 2.hours, status: @world.done, assigned_to: @world.pm)
    # first such move wins, later ones do not count it twice
    twice = tickets(@world.devops, 1, status: @world.in_progress).first
    change(twice, at: @now - 5.hours, status: @world.done)
    change(twice, at: @now - 4.hours, status: @world.in_progress)
    change(twice, at: @now - 3.hours, status: @world.released, assigned_to: @world.lead)
    # no assignee change at all: the current assignee; finished before the period: nobody
    plain = tickets(@world.support, 1, status: @world.in_progress).first
    change(plain, at: @now - 1.hour, status: @world.closed)
    old = tickets(@world.dev, 1, status: @world.in_progress).first
    change(old, at: @now - 10.days, status: @world.done)
    # an unassigned ticket credits nobody
    free = @world.ticket(status: @world.in_progress)
    change(free, at: @now - 1.hour, status: @world.done)

    assert_equal({ @world.tester.id => 1, @world.pm.id => 1, @world.devops.id => 1, @world.support.id => 1 }, history.call)
    assert_equal 1, Pulse::History.new(Pulse::Scope.new(user: @world.lead, days: 30)).finished[@world.dev.id]
  end

  def test_finished_only_counts_tickets_the_viewer_can_open
    hidden = tickets(@world.tester, 1, status: @world.in_progress, project: @world.api).first
    change(hidden, at: @now - 1.hour, status: @world.done)
    @world.api.update!(inherit_members: false)

    assert_equal({ @world.tester.id => 1 }, Pulse::History.new(Pulse::Scope.new(user: User.find_by(login: 'admin'))).finished)
    assert_equal({}, Pulse::History.new(Pulse::Scope.new(user: @world.dev)).finished)
  end

  def test_people_threshold
    tickets(@world.devops, 2)
    tickets(@world.dev, 3)
    login
    body = team

    assert_equal [@world.dev.id], body['people'].map { |p| p['id'] }
    assert_equal 1, row(body, 'ops')['people']
    assert_equal 2, row(body, 'ops')['total']['n']

    @world.configure!('team_min_open' => 2)

    assert_equal [@world.dev.id, @world.devops.id], team['people'].map { |p| p['id'] }
  end

  def test_people_rows
    tickets(@world.dev, 2, status: @world.in_progress)
    tickets(@world.dev, 1, status: @world.feedback)
    tickets(@world.dev, 1, status: @world.new)
    tickets(@world.devops, 3, status: @world.in_review)
    tickets(@world.dev, 1, status: @world.released, closed_on: @now)
    user = login
    body = team
    dev = person(body, @world.dev)

    assert_equal [@world.devops.id, @world.dev.id], body['people'].map { |p| p['id'] }, 'sorted by being worked on, then total'
    assert_equal @world.dev.name, dev['name']
    assert_equal 'devs', dev['role']
    assert_equal({ 'working' => 2, 'waiting' => 1, 'done' => 0, 'new' => 1, 'hold' => 0, 'other' => 0 }, dev['counts'])
    assert_equal [2, 1], [dev['working']['n'], dev['waiting']['n']]
    assert_matches_list(num(dev['working']), user)
    assert_matches_list(num(dev['waiting']), user)
    assert_equal 'ops', person(body, @world.devops)['role']
  end

  def test_finished_number_of_a_person
    tickets(@world.dev, 3, status: @world.in_progress)
    done = tickets(@world.dev, 1, status: @world.in_progress).first
    change(done, at: @now - 1.hour, status: @world.done)
    login
    finished = person(team, @world.dev)['finished']

    assert_equal 1, finished['n']
    assert_equal false, finished['exact']
    assert_includes finished['url'], 'assigned_to_id'
    assert_includes finished['url'], @world.dev.id.to_s
  end

  def test_me_flag_and_stale
    tickets(@world.dev, 3, status: @world.in_progress, updated_on: @now - 40.days)
    tickets(@world.dev, 1, status: @world.in_progress)
    tickets(@world.devops, 3, status: @world.in_progress)
    user = login(@world.dev)
    body = team

    assert_equal [true, false], [person(body, @world.dev)['me'], person(body, @world.devops)['me']]
    assert_equal 1, body['people'].count { |p| p['me'] }
    assert_equal 3, person(body, @world.dev)['stale_30d']['n']
    assert_equal 0, person(body, @world.devops)['stale_30d']['n']
    assert_matches_list(num(person(body, @world.dev)['stale_30d']), user)
    assert_equal 3, row(body, 'devs')['stale_30d']
    assert_equal 0, row(body, 'ops')['stale_30d']
  end

  def test_people_counts_respect_visibility
    tickets(@world.tester, 3, status: @world.in_progress, project: @world.api)
    tickets(@world.tester, 1, status: @world.in_progress)
    tickets(@world.tester, 1, status: @world.in_progress, project: @world.api, updated_on: @now - 40.days)
    @world.api.update!(inherit_members: false) # api is now closed to the developer
    login(@world.dev)
    visible = team

    assert_empty visible['people']
    assert_equal 1, row(visible, 'qa')['total']['n']
    assert_equal 0, row(visible, 'qa')['stale_30d']

    reset!
    log_user('admin', 'admin')
    admin = team

    assert_equal [@world.tester.id], admin['people'].map { |p| p['id'] }
    assert_equal 5, person(admin, @world.tester)['counts']['working']
    assert_equal 1, row(admin, 'qa')['stale_30d']
  end

  def test_groups_as_assignees_are_skipped
    Setting.issue_group_assignment = '1'
    tickets(@world.devs, 4, status: @world.in_progress)
    login
    body = team

    assert_empty body['people']
    assert_equal 0, row(body, 'devs')['total']['n']
    assert_equal 0, body['roles'].sum { |r| r['total']['n'] }
  end

  def test_overview_roles_are_the_teams_roles
    tickets(@world.dev, 3)
    tickets(@world.tester, 2, status: @world.feedback)
    change(tickets(@world.dev, 1).first, at: @now - 1.hour, status: @world.done)
    login
    overview = JSON.parse(get('/pulse/api/overview') && response.body)

    assert_equal team['roles'], overview['roles']
    assert_equal 7, overview['roles'].size
    assert_equal 1, row(overview, 'devs')['finished']
  end

  def test_viewer_without_memberships_gets_zeros
    tickets(@world.dev, 3)
    login(@world.outsider)
    body = team

    assert_empty body['people']
    assert_equal %w[leads ops qa csd pms devs other], body['roles'].map { |r| r['key'] }
    assert(body['roles'].all? { |r| r['total']['n'].zero? && r['finished'].zero? && r['stale_30d'].zero? })
    assert(body['roles'].all? { |r| r['counts'].values.all?(&:zero?) })
    assert_equal 1, row(body, 'devs')['people']
  end

  def test_viewer_of_a_sub_project_only_gets_no_links
    tickets(@world.tester, 3, project: @world.api)
    Member.create!(project: @world.api, principal: @world.outsider, roles: [@world.member_role])
    login(@world.outsider)
    body = team

    assert_equal 3, row(body, 'qa')['total']['n']
    assert_nil row(body, 'qa')['total']['url']
    assert_nil person(body, @world.tester)['working']['url']
    assert_nil person(body, @world.tester)['finished']['url']
  end

  def test_unknown_role_groups_and_no_roles_are_safe
    tickets(@world.dev, 3)
    @world.configure!('roles' => [{ 'key' => 'ghost', 'label' => 'Ghost', 'group_ids' => [999_999], 'position' => 1 }])
    login
    body = team

    assert_equal %w[ghost other], body['roles'].map { |r| r['key'] }
    assert_equal 0, row(body, 'ghost')['people']
    assert_equal 3, row(body, 'other')['total']['n']
    assert_equal 'other', person(body, @world.dev)['role']

    @world.configure!('roles' => [])

    assert_equal ['other'], team['roles'].map { |r| r['key'] }
  end

  def test_team_endpoint_is_json_api
    get '/pulse/api/team'
    assert_response :unauthorized
    @world.configure!('buckets' => {})
    login
    get '/pulse/api/team'
    assert_response :service_unavailable
    @world.configure!
    body = team('days' => '30', 'project' => 'api')

    assert_equal %w[meta roles people unmapped].sort, body.keys.sort
    assert_equal 30, body['meta']['days']
    assert_equal 'api', body['meta']['project']['identifier']
  end

  # One grouped query per figure, never one per person.
  def test_team_runs_a_bounded_number_of_queries
    8.times do |i|
      user = User.create!(login: "extra#{i}", firstname: 'Extra', lastname: "Pulse#{i}", mail: "extra#{i}@example.test")
      tickets(user, 3)
    end
    tickets(@world.dev, 3)
    change(tickets(@world.dev, 1).first, at: @now - 1.hour, status: @world.done)
    scope = Pulse::Scope.new(user: @world.lead)
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] }
    body = nil
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { body = Pulse::Team.new(scope).to_h }
    on_issues = queries.grep(/FROM "issues"/)

    assert_equal 9, body[:people].size
    assert_operator on_issues.size, :<=, 3, on_issues.join("\n")
    assert_operator queries.size, :<=, 50, queries.join("\n")
  end
end
