# frozen_string_literal: true

require_relative '../test_helper'

# The roles, finished credit and people of /glance/api/team, over a small known company.
class TeamApiTest < Redmine::IntegrationTest
  def setup
    super
    @world = GlanceWorld.build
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
    log_user(user.login, GlanceWorld::PASSWORD)
    user
  end

  def team(params = {})
    get '/glance/api/team', params: params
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

  # A number matches its list; when nobody can be in the list there is no link and the number is zero.
  def assert_list(figure, user, message)
    if figure['url']
      assert_matches_list(num(figure), user, message)
    else
      assert_equal 0, figure['n'], message
    end
  end

  def test_role_first_match
    @world.devs.users << @world.devops # in ops and in devs: the first role in the settings' order wins
    tickets(@world.devops, 3)
    tickets(@world.dev, 3)
    tickets(@world.lead, 3)
    tickets(@world.outsider, 3) # in no group
    login
    body = team

    assert_equal 'ops', person(body, @world.devops)['role']
    assert_equal 'devs', person(body, @world.dev)['role']
    assert_equal 'leads', person(body, @world.lead)['role']
    assert_equal 'other', person(body, @world.outsider)['role']
    assert_equal [1, 1, 1, 1], %w[ops devs leads other].map { |key| row(body, key)['people'] }
    assert_equal [3, 3, 3, 3], %w[ops devs leads other].map { |key| row(body, key)['total']['n'] }
    assert_equal 'Developers', row(body, 'devs')['label']
    assert_equal 'Other', row(body, 'other')['label']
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

  # Every number of a role row (and of Everyone) has a Redmine list behind it that gives the same count; Finished is
  # the nearest list and says so.
  def test_role_and_everyone_numbers_match_their_lists
    @world.devs.users << @world.devops
    tickets(@world.devops, 2, status: @world.in_progress)
    tickets(@world.devops, 1, status: @world.feedback)
    tickets(@world.dev, 2, status: @world.in_review)
    tickets(@world.dev, 1, status: @world.new, updated_on: @now - 40.days)
    tickets(@world.tester, 3, status: @world.feedback, updated_on: @now - 50.days)
    tickets(@world.outsider, 2, status: @world.in_progress)
    tickets(@world.tester, 1, status: @world.on_hold)
    tickets(@world.dev, 1, status: @world.released, closed_on: @now) # closed: not open
    change(tickets(@world.dev, 1).first, at: @now - 1.hour, status: @world.done)
    user = login
    body = team
    rows = body['roles'] + [body['everyone']]

    assert_equal 'everyone', body['everyone']['key']
    assert_equal 'Everyone', body['everyone']['label']
    assert_equal body['roles'].sum { |r| r['people'] }, body['everyone']['people']
    rows.each do |r|
      %w[total working waiting stale_30d].each do |figure|
        assert_list(r[figure], user, "#{r['key']} #{figure}")
      end
      assert_equal false, r['finished']['exact']
      assert_equal true, (%w[total working waiting stale_30d].all? { |figure| r[figure]['exact'] })
    end
    %w[total working waiting stale_30d finished].each do |figure|
      assert_equal body['roles'].sum { |r| r[figure]['n'] }, body['everyone'][figure]['n'], figure
    end
    assert_equal body['roles'].sum { |r| r['counts']['working'] }, body['everyone']['counts']['working']
    assert_equal [3, 3, 3, 1], [row(body, 'ops')['total']['n'], row(body, 'qa')['waiting']['n'], row(body, 'qa')['stale_30d']['n'], body['everyone']['finished']['n']]
    assert_includes body['everyone']['working']['url'], "v[assigned_to_id][]=#{@world.outsider.id}"
    assert_includes row(body, 'devs')['finished']['url'], "v[assigned_to_id][]=#{@world.dev.id}"
    assert_not_includes row(body, 'devs')['finished']['url'], "v[assigned_to_id][]=#{@world.tester.id}"
  end

  # A link names only the people who can be in its list (open tickets for the open-ticket links, a credited
  # finished ticket for the finished one), so it stays short however many idle accounts a role has.
  def test_role_links_name_only_the_people_with_tickets
    idle = User.create!(login: 'idle', firstname: 'Idle', lastname: 'Glance', mail: 'idle@example.test')
    @world.devs.users << idle
    tickets(@world.dev, 2, status: @world.in_progress)
    tickets(@world.dev, 1, status: @world.feedback, updated_on: @now - 40.days)
    change(tickets(@world.dev, 1).first, at: @now - 1.hour, status: @world.done)
    user = login
    body = team
    devs = row(body, 'devs')

    assert_equal 2, devs['people']
    %w[total working waiting stale_30d finished].each do |figure|
      assert_includes devs[figure]['url'], "v[assigned_to_id][]=#{@world.dev.id}", figure
      assert_not_includes devs[figure]['url'], "v[assigned_to_id][]=#{idle.id}", figure
      assert_includes body['everyone'][figure]['url'], "v[assigned_to_id][]=#{@world.dev.id}", figure
      assert_not_includes body['everyone'][figure]['url'], "v[assigned_to_id][]=#{idle.id}", figure
    end
    %w[total working waiting stale_30d].each { |figure| assert_matches_list(num(devs[figure]), user, figure) }
    # a role with nobody to list has a number and no link
    assert_equal({ 'n' => 0, 'url' => nil, 'exact' => true }, row(body, 'qa')['total'])
    assert_equal({ 'n' => 0, 'url' => nil, 'exact' => false }, row(body, 'qa')['finished'])
  end

  def test_people_in_no_role_group_are_other_and_counted_as_unmapped
    tickets(@world.own_only, 2, status: @world.in_review)
    tickets(@world.outsider, 1, status: @world.feedback)
    tickets(@world.outsider, 1, status: @world.released, closed_on: @now) # closed: not an open ticket
    tickets(@world.dev, 4) # in a mapped group
    User.create!(login: 'idle', firstname: 'Idle', lastname: 'Glance', mail: 'idle@example.test') # no ticket
    login
    body = team

    assert_equal 2, body['unmapped']
    assert_equal 2, row(body, 'other')['people']
    assert_equal 3, row(body, 'other')['total']['n']
    assert_equal 1, row(body, 'devs')['people']
  end

  def test_unmapped_only_counts_people_with_tickets_the_viewer_can_open
    tickets(@world.own_only, 1, project: @world.api)
    tickets(@world.outsider, 1)
    @world.api.update!(inherit_members: false) # api is now closed to the developer
    login(@world.dev)

    assert_equal 1, team['unmapped']

    reset!
    log_user('admin', 'admin')

    assert_equal 2, team['unmapped']
  end

  def test_locked_people_with_open_tickets_count
    locked = User.create!(login: 'gone', firstname: 'Gone', lastname: 'Glance', mail: 'gone@example.test',
                          status: Principal::STATUS_LOCKED)
    @world.devs.users << locked
    stray = User.create!(login: 'stray', firstname: 'Stray', lastname: 'Glance', mail: 'stray@example.test',
                         status: Principal::STATUS_LOCKED)
    tickets(locked, 3)
    tickets(stray, 1)
    tickets(@world.dev, 3)
    login
    body = team

    assert_equal [@world.dev.id, locked.id].sort, body['people'].map { |p| p['id'] }.sort
    assert_equal 'devs', person(body, locked)['role']
    assert_equal 6, row(body, 'devs')['total']['n']
    assert_equal 1, row(body, 'devs')['people'], 'a role counts its active group members'
    assert_equal 1, row(body, 'other')['total']['n']
    assert_equal 1, row(body, 'other')['people']
    assert_equal 1, body['unmapped']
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

    assert_equal 1, row(body, 'devs')['finished']['n']
    assert_equal 0, row(body, 'pms')['finished']['n']
    assert_equal 1, body['roles'].sum { |r| r['finished']['n'] }
  end

  def test_finished_rules
    everyone = [@world.dev, @world.tester, @world.devops, @world.support, @world.pm, @world.lead]
    everyone.each { |user| tickets(user, 1, status: @world.new) } # each is a person (team_min_open 1)
    @world.configure!('team_min_open' => 1)
    # reassigned before it was Done: the assignee then
    early = tickets(@world.dev, 1).first
    change(early, at: @now - 3.hours, assigned_to: @world.tester)
    change(early, at: @now - 2.hours, status: @world.done)
    # the same journal sets the assignee and the status: the new assignee
    same = tickets(@world.dev, 1).first
    change(same, at: @now - 2.hours, status: @world.done, assigned_to: @world.pm)
    # first such move wins, later ones do not count it twice
    twice = tickets(@world.devops, 1).first
    change(twice, at: @now - 5.hours, status: @world.done)
    change(twice, at: @now - 4.hours, status: @world.in_progress)
    change(twice, at: @now - 3.hours, status: @world.released, assigned_to: @world.lead)
    # no assignee change at all: the current assignee; finished before the period: nobody
    plain = tickets(@world.support, 1).first
    change(plain, at: @now - 1.hour, status: @world.closed)
    old = tickets(@world.dev, 1).first
    change(old, at: @now - 10.days, status: @world.done)
    # an unassigned ticket credits nobody
    free = @world.ticket(status: @world.in_progress)
    change(free, at: @now - 1.hour, status: @world.done)
    login
    week = team
    month = team('days' => '30')
    finished = ->(body) { everyone.map { |user| person(body, user)['finished']['n'] } }

    assert_equal [0, 1, 1, 1, 1, 0], finished.call(week)
    assert_equal [1, 1, 1, 1, 1, 0], finished.call(month)
    assert_equal 4, week['roles'].sum { |r| r['finished']['n'] }
    assert_equal 5, month['roles'].sum { |r| r['finished']['n'] }
  end

  # Timestamps can be whole seconds: a journal made after the finishing one in the same second is later.
  def test_finished_credit_with_journals_in_the_same_second
    [@world.dev, @world.tester, @world.pm, @world.devops].each { |user| tickets(user, 1, status: @world.new) }
    @world.configure!('team_min_open' => 1)
    at = @now - 1.hour
    # an automated Done, then a hand-off to the release owner in the same second: the first assignee
    handed = tickets(@world.dev, 1).first
    change(handed, at: at, status: @world.done)
    change(handed, at: at, assigned_to: @world.pm)
    # two finishing journals in the same second (Done, then Released with a hand-off): the first, by id
    both = tickets(@world.tester, 1).first
    change(both, at: at, status: @world.done)
    change(both, at: at, status: @world.released, assigned_to: @world.devops)
    login
    body = team

    assert_equal [1, 1, 0, 0], [@world.dev, @world.tester, @world.pm, @world.devops].map { |user| person(body, user)['finished']['n'] }
    assert_equal 2, body['roles'].sum { |r| r['finished']['n'] }
  end

  def test_finished_only_counts_tickets_the_viewer_can_open
    hidden = tickets(@world.tester, 1, status: @world.in_progress, project: @world.api).first
    change(hidden, at: @now - 1.hour, status: @world.done)
    @world.api.update!(inherit_members: false)
    login(@world.dev)

    assert_equal 0, row(team, 'qa')['finished']['n']

    reset!
    log_user('admin', 'admin')

    assert_equal 1, row(team, 'qa')['finished']['n']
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
    assert_equal 3, row(body, 'devs')['stale_30d']['n']
    assert_equal 0, row(body, 'ops')['stale_30d']['n']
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
    assert_equal 0, row(visible, 'qa')['stale_30d']['n']

    reset!
    log_user('admin', 'admin')
    admin = team

    assert_equal [@world.tester.id], admin['people'].map { |p| p['id'] }
    assert_equal 5, person(admin, @world.tester)['counts']['working']
    assert_equal 1, row(admin, 'qa')['stale_30d']['n']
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
    overview = JSON.parse(get('/glance/api/overview') && response.body)

    assert_equal team['roles'], overview['roles']
    assert_equal 7, overview['roles'].size
    assert_equal 1, row(overview, 'devs')['finished']['n']
  end

  def test_viewer_without_memberships_gets_zeros
    tickets(@world.dev, 3)
    login(@world.outsider)
    body = team

    assert_empty body['people']
    assert_equal %w[leads ops qa csd pms devs other], body['roles'].map { |r| r['key'] }
    assert(body['roles'].all? { |r| r['total']['n'].zero? && r['finished']['n'].zero? && r['stale_30d']['n'].zero? && r['working']['n'].zero? && r['waiting']['n'].zero? })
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
    get '/glance/api/team'
    assert_response :unauthorized
    @world.configure!('buckets' => {})
    login
    get '/glance/api/team'
    assert_response :service_unavailable
    @world.configure!
    body = team('days' => '30', 'project' => 'api')

    assert_equal %w[meta roles everyone people unmapped].sort, body.keys.sort
    assert_equal 30, body['meta']['days']
    assert_equal 'api', body['meta']['project']['identifier']
  end

  # One grouped query per figure, never one per person. Measured on the request (session, user and settings
  # lookups included): 61 to 66 queries, 3 of them on issues.
  def test_team_runs_a_bounded_number_of_queries
    8.times do |i|
      user = User.create!(login: "extra#{i}", firstname: 'Extra', lastname: "Glance#{i}", mail: "extra#{i}@example.test")
      tickets(user, 3)
    end
    tickets(@world.dev, 3)
    change(tickets(@world.dev, 1).first, at: @now - 1.hour, status: @world.done)
    login
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] }
    body = nil
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { body = team }
    on_issues = queries.grep(/FROM "issues"/)

    assert_equal 9, body['people'].size
    assert_operator on_issues.size, :<=, 3, on_issues.join("\n")
    assert_operator queries.size, :<=, 73, queries.join("\n")
  end
end
