# frozen_string_literal: true

require_relative '../test_helper'

# /glance/api/initiatives and the Overview's initiatives gauge, over a small known company.
class InitiativesApiTest < Redmine::IntegrationTest
  def setup
    super
    @world = GlanceWorld.build
    @now = Time.current
    @today = Date.today
    @active = IssueStatus.create!(name: 'Initiative active')
    @review = IssueStatus.create!(name: 'Initiative review')
    @planned = IssueStatus.create!(name: 'Initiative planned')
    @live = IssueStatus.create!(name: 'Initiative live')
    @completed = IssueStatus.create!(name: 'Initiative completed', is_closed: true)
    @blocked = IssueStatus.create!(name: 'Initiative blocked')
    @world.configure!(
      'initiative_groups' => [@live, @active, @review, @planned, @completed].map(&:id), # @blocked is in no listed group
      'initiative_active_status_ids' => [@active.id, @review.id]
    )
  end

  def fields
    @world.fields
  end

  # An initiative in the Initiatives project. Fields: target (a Date), health, stage, next_stage, impact and
  # owner (a user).
  def initiative(status: @active, subject: nil, target: nil, health: nil, stage: nil, next_stage: nil, impact: nil, owner: nil)
    values = { fields[:target] => target&.iso8601, fields[:health] => health, fields[:stage] => stage,
               fields[:next_stage] => next_stage, fields[:impact] => impact, fields[:owner] => owner&.id&.to_s }.compact
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: status, subject: subject, values: values)
  end

  def child(parent, project: @world.api, status: @world.in_progress, **attrs)
    @world.ticket(project: project, status: status, parent: parent, **attrs)
  end

  # A note on a ticket at `at`.
  def note(issue, at:, by: @world.dev, private: false)
    previous = User.current
    User.current = by
    issue = Issue.find(issue.id)
    issue.init_journal(by, 'an update')
    issue.current_journal.private_notes = true if private
    issue.save!
    Journal.where(id: issue.current_journal.id).update_all(created_on: at)
  ensure
    User.current = previous
  end

  def login(user = @world.lead)
    log_user(user.login, GlanceWorld::PASSWORD)
    user
  end

  def initiatives(params = {})
    get '/glance/api/initiatives', params: params
    assert_response :success
    JSON.parse(response.body)
  end

  def overview
    get '/glance/api/overview'
    assert_response :success
    JSON.parse(response.body)
  end

  def items(body, status = nil)
    groups = status ? body['groups'].select { |g| g['status']['id'] == status.id } : body['groups']
    groups.flat_map { |g| g['items'] }
  end

  def item(body, issue)
    items(body).find { |i| i['id'] == issue.id }
  end

  def test_groups_follow_settings_order_and_sort_by_updates
    login
    quiet = initiative(subject: 'Quiet')
    busy = initiative(subject: 'Busy')
    middle = initiative(subject: 'Middle')
    live = initiative(status: @live, subject: 'Live one')
    3.times { note(busy, at: @now - 1.day) }
    note(child(middle), at: @now - 2.days)
    note(middle, at: @now - 3.days)
    note(quiet, at: @now - 20.days) # outside the 7 day period

    body = initiatives

    assert_equal true, body['visible']
    assert_equal [@live, @active, @review, @planned, @completed].map(&:id), body['groups'].map { |g| g['status']['id'] }
    assert_equal ['Initiative live', 'Initiative active', 'Initiative review', 'Initiative planned', 'Initiative completed'],
                 body['groups'].map { |g| g['status']['name'] }
    assert_equal [], items(body, @planned)
    assert_equal [live.id], items(body, @live).map { |i| i['id'] }
    assert_equal [busy.id, middle.id, quiet.id], items(body, @active).map { |i| i['id'] }
    assert_equal [3, 2, 0], items(body, @active).map { |i| i['updates'] }
  end

  def test_updates_follow_the_period_and_last_activity_stays_the_latest_overall
    login
    one = initiative
    note(one, at: @now - 20.days)
    note(child(one), at: @now - 10.days)

    week = item(initiatives, one)
    month = item(initiatives('days' => '30'), one)

    assert_equal 0, week['updates']
    assert_equal 2, month['updates']
    assert_equal week['last_activity'], month['last_activity']
    assert_in_delta (@now - 10.days).to_f, Time.iso8601(week['last_activity']).to_f, 5
  end

  def test_an_initiative_nobody_touched_has_no_last_activity
    login
    one = initiative

    assert_nil item(initiatives, one)['last_activity']
  end

  def test_children_across_projects_and_buckets
    login
    one = initiative
    other = initiative(subject: 'Other')
    w = @world
    child(one, project: w.web, status: w.in_progress)
    working = child(one, project: w.api, status: w.in_qa)
    child(working, project: w.api, status: w.feedback) # a grandchild counts too
    child(one, project: w.web, status: w.blocked)
    child(one, project: w.api, status: w.done)
    child(one, project: w.api, status: w.new)
    child(one, project: w.api, status: w.on_hold)
    child(one, project: w.web, status: w.released)
    child(one, project: w.web, status: w.rejected)
    child(other, project: w.api, status: w.in_progress)

    row = item(initiatives, one)

    assert_equal 9, row['subs']['total']
    assert_equal({ 'working' => 2, 'waiting' => 2, 'done' => 1, 'new' => 1, 'hold' => 1, 'other' => 0, 'closed' => 2 },
                 row['subs']['counts'])
    assert_equal %w[API Web], row['projects']
    assert_equal({ 'total' => 1, 'counts' => { 'working' => 1, 'waiting' => 0, 'done' => 0, 'new' => 0, 'hold' => 0,
                                               'other' => 0, 'closed' => 0 } },
                 item(initiatives, other)['subs'])
  end

  def test_an_open_status_without_a_bucket_counts_as_other
    login
    one = initiative
    child(one, status: @planned)

    counts = item(initiatives, one)['subs']['counts']

    assert_equal 1, counts['other']
    assert_equal 0, counts['closed']
  end

  def test_initiative_without_children
    login
    one = initiative

    row = item(initiatives, one)

    assert_equal 0, row['subs']['total']
    assert_equal [], row['projects']
    assert_equal [0], row['subs']['counts'].values.uniq
  end

  def test_hidden_children_are_not_counted
    login
    one = initiative
    child(one, project: @world.api)
    child(one, project: @world.other_root) # a project the viewer cannot open
    old = Project.create!(name: 'Retired', identifier: 'retired', parent: @world.eng, is_public: false,
                          tracker_ids: [@world.task.id], enabled_module_names: %w[issue_tracking], inherit_members: true)
    child(one, project: old)
    old.reload.archive

    row = item(initiatives, one)

    assert_equal 1, row['subs']['total']
    assert_equal ['API'], row['projects']
    refute_includes response.body, 'Elsewhere'
    refute_includes response.body, 'Retired'
  end

  def test_initiatives_the_viewer_cannot_open_are_not_listed
    login(@world.own_only)
    initiative(subject: 'Not mine')

    body = initiatives

    assert_equal true, body['visible']
    assert_equal [], items(body)
    assert_equal 0, body['facts']['total']
  end

  def test_late_and_facts
    login
    late_healthy = initiative(subject: 'Late healthy', target: @today - 1, health: 'Healthy')
    late_risk = initiative(subject: 'Late at risk', target: @today - 40, health: 'At Risk', status: @review)
    on_time = initiative(subject: 'On time', target: @today + 10, health: 'Critical')
    today = initiative(subject: 'Due today', target: @today)
    bare = initiative(subject: 'Bare')
    planned_late = initiative(subject: 'Planned late', target: @today - 5, status: @planned, health: 'Healthy')
    live_ahead = initiative(subject: 'Live ahead', target: @today + 20, status: @live)
    blocked_late = initiative(subject: 'Blocked late', target: @today - 70, status: @blocked)
    closed_late = initiative(subject: 'Completed late', target: @today - 90, status: @completed, health: 'Healthy')
    child(late_healthy)
    child(on_time)

    body = initiatives

    assert_equal 1, item(body, late_healthy)['late_days']
    assert_equal 40, item(body, late_risk)['late_days']
    assert_equal(-10, item(body, on_time)['late_days'])
    assert_equal 0, item(body, today)['late_days']
    assert_nil item(body, bare)['late_days']
    assert_nil item(body, bare)['target']
    assert_nil item(body, bare)['health']
    # every open status gets the relative text; a closed one (and no target) gets none
    assert_equal 5, item(body, planned_late)['late_days']
    assert_equal(-20, item(body, live_ahead)['late_days'])
    assert_equal 70, item(body, blocked_late)['late_days']
    assert_nil item(body, closed_late)['late_days']
    assert_equal (@today - 90).iso8601, item(body, closed_late)['target']
    assert_equal (@today - 1).iso8601, item(body, late_healthy)['target']
    assert_equal 'healthy', item(body, late_healthy)['health']
    assert_equal 'at_risk', item(body, late_risk)['health']
    assert_equal 'critical', item(body, on_time)['health']
    # the facts count the active statuses only, whatever the other statuses' late_days
    assert_equal({ 'active' => 5, 'late_active' => 2, 'late_healthy' => 1, 'with_subs' => 2, 'total' => 9 }, body['facts'])
    # the Overview gauge applies the same rule: 2 on time, 2 late and the one with no target is neither
    gauges = overview['gauges']
    assert_equal [5, 2, 2, 1], gauges.values_at('initiatives_active', 'initiatives_on_time', 'initiatives_late', 'initiatives_no_target')
    assert_equal body['facts']['late_active'], gauges['initiatives_late']
    assert_equal body['facts']['active'], gauges['initiatives_active']
  end

  def test_late_days_follow_the_viewer_time_zone
    user = login
    user.pref.update!(time_zone: 'Africa/Nairobi')
    travel_to Time.utc(2026, 12, 8, 22, 30) # already the 9th in Nairobi
    one = initiative(target: Date.new(2026, 12, 8))

    assert_equal 1, item(initiatives, one)['late_days']
    assert_equal '2026-12-09', initiatives['meta']['today']
  end

  def test_fields_and_link
    login
    owner = @world.pm
    one = initiative(subject: 'Wide', stage: 'Build', next_stage: 'Rollout', impact: 'High', owner: owner, health: 'At Risk')

    row = item(initiatives, one)

    assert_equal one.id, row['id']
    assert_equal 'Wide', row['subject']
    assert_equal({ 'id' => @active.id, 'name' => 'Initiative active' }, row['status'])
    assert_equal "/issues/#{one.id}", row['url']
    assert_equal owner.name, row['owner']
    assert_equal 'High', row['impact']
    assert_equal 'Build', row['stage']
    assert_equal 'Rollout', row['next_stage']
    assert_equal 'at_risk', row['health']
  end

  def test_health_goes_through_the_configured_names
    login
    @world.configure!('initiative_groups' => [@active.id],
                      'health_values' => { 'healthy' => 'Fine', 'at_risk' => 'Healthy', 'critical' => 'Critical' })
    fine = initiative(health: 'Healthy')
    other = initiative(health: 'At Risk') # no key maps to At Risk

    body = initiatives

    assert_equal 'at_risk', item(body, fine)['health']
    assert_nil item(body, other)['health']
  end

  def test_missing_fields_are_null
    login
    @world.configure!('initiative_fields' => {})
    one = initiative(target: @today, health: 'Healthy', stage: 'Build')

    row = item(initiatives, one)

    assert_nil row['target']
    assert_nil row['late_days']
    assert_nil row['health']
    assert_nil row['stage']
    assert_nil row['owner']
  end

  def test_impact_list
    login
    initiative(impact: 'Medium')
    initiative(impact: 'High')
    initiative(impact: 'Medium')
    initiative

    assert_equal %w[High Medium], initiatives['impacts']
  end

  def test_a_status_missing_from_the_groups_is_listed_after_them
    login
    @world.configure!('initiative_groups' => [@active.id])
    lost = initiative(status: @live)

    body = initiatives

    assert_equal [@active.id, @live.id], body['groups'].map { |g| g['status']['id'] }
    assert_equal [lost.id], items(body, @live).map { |i| i['id'] }
    assert_equal 1, body['facts']['total']
  end

  def test_viewer_who_cannot_open_initiatives
    initiative(target: @today + 3)
    @world.initiatives.update!(inherit_members: false)
    login

    body = initiatives
    gauges = overview['gauges']

    assert_equal false, body['visible']
    assert_equal [], body['groups']
    assert_equal [], body['impacts']
    assert_equal({ 'active' => 0, 'late_active' => 0, 'late_healthy' => 0, 'with_subs' => 0, 'total' => 0 }, body['facts'])
    assert_nil gauges['initiatives_on_time']
    assert_nil gauges['initiatives_active']
    assert_nil gauges['initiatives_late']
    assert_nil gauges['initiatives_no_target']
  end

  def test_no_initiatives_project_configured
    initiative
    @world.configure!('initiatives_project_id' => nil)
    login

    body = initiatives

    assert_equal false, body['visible']
    assert_equal [], body['groups']
    gauges = overview['gauges']
    assert_equal [nil] * 4, gauges.values_at('initiatives_on_time', 'initiatives_active', 'initiatives_late', 'initiatives_no_target')
  end

  def test_overview_gauge
    login
    initiative(target: @today + 1)
    initiative(target: @today) # due today is still on time
    initiative(target: @today - 1, status: @review)
    initiative # no target date: active, not on time
    initiative(target: @today - 9, status: @planned) # not active

    gauges = overview['gauges']

    assert_equal 2, gauges['initiatives_on_time']
    assert_equal 4, gauges['initiatives_active']
    assert_equal 1, gauges['initiatives_late'] # the review one; the one with no target is not late
    assert_equal 1, gauges['initiatives_no_target']
  end

  def test_overview_gauge_with_no_active_initiatives
    login
    initiative(status: @planned)

    gauges = overview['gauges']

    assert_equal [0, 0, 0, 0], gauges.values_at('initiatives_on_time', 'initiatives_active', 'initiatives_late', 'initiatives_no_target')
  end

  def test_the_project_filter_does_not_narrow_initiatives
    login
    one = initiative
    child(one, project: @world.api)

    body = initiatives('project' => 'web')

    assert_equal [one.id], items(body).map { |i| i['id'] }
    assert_equal 1, item(body, one)['subs']['total']
  end

  def test_errors
    get '/glance/api/initiatives'

    assert_response :unauthorized

    login
    Setting.plugin_glance = { 'config' => '{}' }
    Setting.clear_cache
    get '/glance/api/initiatives'

    assert_response :service_unavailable
  end

  def test_unknown_project_is_not_found
    login
    get '/glance/api/initiatives', params: { project: 'elsewhere' }

    assert_response :not_found
  end

  def with_children(count)
    count.times do |i|
      one = initiative(subject: "Initiative #{i}", target: @today - i, health: 'Healthy', impact: 'High', owner: @world.pm)
      3.times { |n| note(child(one, project: n.zero? ? @world.web : @world.api), at: @now - n.hours) }
    end
  end

  # A user who holds `role` in each of the given projects (and nothing else).
  def member(login, memberships)
    user = User.create!(login: login, firstname: login.capitalize, lastname: 'Glance', mail: "#{login}@example.test",
                        password: GlanceWorld::PASSWORD, password_confirmation: GlanceWorld::PASSWORD, language: 'en')
    memberships.each { |project, role| Member.create!(project: project, principal: user, roles: [role]) }
    user
  end

  # A field only some roles may see is judged in the Initiatives project, where the initiatives live: a role held
  # in another project does not unlock it.
  def test_a_restricted_field_follows_the_role_in_the_initiatives_project
    role = Role.create!(name: 'Glance insider', permissions: %i[view_issues], issues_visibility: 'all')
    elsewhere = member('elsewhere_viewer', @world.initiatives => @world.member_role, @world.api => role)
    inside = member('inside_viewer', @world.initiatives => role)
    one = initiative(target: @today + 2, impact: 'High')
    [fields[:impact], fields[:target]].each { |field| field.update!(visible: false, role_ids: [role.id]) }

    log_user(elsewhere.login, GlanceWorld::PASSWORD)
    row = item(initiatives, one)
    assert_nil row['impact']
    assert_nil row['target']
    assert_equal [], initiatives['impacts']
    # a target the viewer cannot see counts as no target
    assert_equal [0, 1, 0, 1], overview['gauges'].values_at('initiatives_on_time', 'initiatives_active', 'initiatives_late', 'initiatives_no_target')

    reset!
    log_user(inside.login, GlanceWorld::PASSWORD)
    row = item(initiatives, one)
    assert_equal 'High', row['impact']
    assert_equal (@today + 2).iso8601, row['target']
    assert_equal [1, 1, 0, 0], overview['gauges'].values_at('initiatives_on_time', 'initiatives_active', 'initiatives_late', 'initiatives_no_target')
  end

  # Journals the viewer cannot see do not count: a project they cannot open, an archived project, a private note
  # by someone else.
  def test_journals_the_viewer_cannot_see_do_not_count
    login
    one = initiative
    shown = child(one)
    note(shown, at: @now - 3.days)
    base = item(initiatives, one)

    hidden = child(one, project: @world.other_root)
    note(hidden, at: @now - 1.hour)
    old = Project.create!(name: 'Retired', identifier: 'retired', parent: @world.eng, is_public: false,
                          tracker_ids: [@world.task.id], enabled_module_names: %w[issue_tracking], inherit_members: true)
    gone = child(one, project: old)
    note(gone, at: @now - 2.hours)
    old.reload.archive
    note(shown, at: @now - 3.hours, private: true)

    row = item(initiatives, one)

    assert_equal 1, base['updates']
    assert_equal 1, row['updates']
    assert_equal base['last_activity'], row['last_activity']
  end

  def with_children(count)
    count.times do |i|
      one = initiative(subject: "Initiative #{i}", target: @today - i, health: 'Healthy', impact: 'High', owner: @world.pm)
      3.times { |n| note(child(one, project: n.zero? ? @world.web : @world.api), at: @now - n.hours) }
    end
  end

  # The queries one request to the endpoint runs, and its payload.
  def measure
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] }
    body = nil
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { body = initiatives }
    [queries, body]
  end

  # A fixed number of grouped queries however many initiatives there are, never one per initiative.
  def test_initiatives_run_a_fixed_number_of_queries
    login
    with_children(2)
    measure # the first request fills caches (the viewer's preferences and the like)
    few, = measure
    with_children(10)
    many, body = measure

    assert_equal 12, items(body).size
    assert_equal few.size, many.size, many.join("\n")
    assert_operator many.grep(/FROM "issues"/).size, :<=, 2, many.join("\n")
    assert_operator many.size, :<=, 65, many.join("\n")
  end
end
