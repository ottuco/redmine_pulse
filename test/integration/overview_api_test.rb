# frozen_string_literal: true

require_relative '../test_helper'

# The numbers of /glance/api/overview, over a small known company.
class OverviewApiTest < Redmine::IntegrationTest
  PIPELINE_LABELS = ['New', 'In progress', 'In review', 'In QA', 'In UAT', 'Done', 'Released'].freeze

  def setup
    super
    @world = GlanceWorld.build
    @world.configure!
    @now = Time.current
  end

  # 4 New, 3 In progress + 1 Reopened, 1 In review, 2 In QA, 0 In UAT, 2 Feedback (one untouched for 40 days),
  # 1 Blocked, 1 On hold, 3 Done, 2 Released and 1 Declined (all three closed today). Of them 3 are Security
  # tasks: 2 New (one Urgent) and 1 In progress. One Done ticket was created 40 days ago.
  def build_company
    w = @world
    2.times { w.ticket(status: w.new) }
    w.ticket(status: w.new, tracker: w.security, priority: w.urgent)
    w.ticket(status: w.new, tracker: w.security)
    w.ticket(status: w.in_progress, tracker: w.security)
    2.times { w.ticket(project: w.api, status: w.in_progress, tracker: w.bug) }
    w.ticket(status: w.reopened)
    w.ticket(status: w.in_review)
    2.times { w.ticket(project: w.web, status: w.in_qa) }
    w.ticket(status: w.feedback, updated_on: @now - 40.days)
    w.ticket(status: w.feedback)
    w.ticket(status: w.blocked)
    w.ticket(status: w.on_hold)
    2.times { w.ticket(status: w.done) }
    w.ticket(status: w.done, created_on: @now - 40.days)
    2.times { move(w.ticket(status: w.done), w.released) }
    w.ticket(status: w.rejected, closed_on: @now)
    w.ticket(project: w.initiatives, tracker: w.initiative, status: w.new)
  end

  def move(issue, status, at: nil, by: @world.dev)
    previous = User.current
    User.current = by
    issue = Issue.find(issue.id)
    issue.init_journal(by)
    issue.status = status
    issue.save!
    Journal.where(id: issue.current_journal.id).update_all(created_on: at) if at
    issue
  ensure
    User.current = previous
  end

  def overview(params = {})
    get '/glance/api/overview', params: params
    assert_response :success
    JSON.parse(response.body)
  end

  def login(user = @world.dev)
    log_user(user.login, GlanceWorld::PASSWORD)
    user
  end

  def test_pipeline_counts_and_order
    build_company
    login
    pipeline = overview['pipeline']

    assert_equal PIPELINE_LABELS, pipeline.map { |s| s['label'] }
    assert_equal [4, 4, 1, 2, 0, 3, 2], pipeline.map { |s| s['now']['n'] }
    assert_equal 1, pipeline.find { |s| s['label'] == 'In progress' }['reopened']
    assert_nil pipeline.find { |s| s['label'] == 'In QA' }['reopened']
    assert_equal 0, pipeline.find { |s| s['label'] == 'In UAT' }['moved_in']['n']
    assert_nil pipeline.last['moved_in']
    assert_equal [true] * 6 + [false], pipeline.map { |s| s['now']['exact'] }
  end

  def test_pipeline_stages_say_their_colour_and_whether_they_are_new
    build_company
    login
    pipeline = overview['pipeline']

    assert_equal %w[new working working working working done released], pipeline.map { |s| s['kind'] }
    # only the stage the settings mark `new` carries the tag (In UAT); a missing key means false
    assert_equal [false, false, false, false, true, false, false], pipeline.map { |s| s['tag_new'] }
  end

  def test_pipeline_stage_numbers_open_the_lists_they_count
    build_company
    user = login

    overview['pipeline'].first(6).each { |stage| assert_matches_list(stage['now'].transform_keys(&:to_sym), user) }
  end

  def test_moves_count_status_changes_in_period
    build_company
    login
    move(@world.ticket(status: @world.new), @world.in_progress)
    move(@world.ticket(status: @world.new), @world.in_progress, at: @now - 10.days)
    # moving twice into the stage still counts one ticket
    twice = @world.ticket(status: @world.new)
    move(twice, @world.in_progress)
    move(twice, @world.reopened)

    stage = ->(body) { body['pipeline'].find { |s| s['label'] == 'In progress' }['moved_in'] }
    seven = stage.call(overview)
    thirty = stage.call(overview('days' => '30'))

    assert_equal 2, seven['n']
    assert_equal 3, thirty['n']
    assert_equal false, seven['exact']
    assert_match %r{\A/projects/eng/issues\?}, seven['url']
  end

  def test_moves_only_count_visible_tickets_in_scope
    move(@world.ticket(status: @world.new), @world.in_progress)
    move(@world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.new), @world.in_progress)
    move(@world.ticket(project: @world.other_root, status: @world.new), @world.in_progress)
    hidden = @world.ticket(project: @world.api, status: @world.new)
    move(hidden, @world.in_progress)
    @world.api.update!(inherit_members: false)

    moved_in = ->(body) { body['pipeline'].find { |s| s['label'] == 'In progress' }['moved_in']['n'] }
    login
    assert_equal 1, moved_in.call(overview)
    reset!
    log_user('admin', 'admin')
    assert_equal 2, moved_in.call(overview)
  end

  def test_released_stage_shows_moves_in_the_period
    build_company
    move(@world.ticket(status: @world.done), @world.released, at: @now - 10.days)
    login

    assert_equal 2, overview['pipeline'].last['now']['n']
    assert_equal 3, overview('days' => '30')['pipeline'].last['now']['n']
  end

  # The nearest list to "moved into Released": the Released tickets closed in the period, not every one ever.
  def test_released_stage_links_to_the_tickets_released_in_the_period
    build_company
    @world.ticket(status: @world.released, closed_on: @now - 10.days)
    user = login
    released = overview['pipeline'].last['now']
    query = Rack::Utils.parse_nested_query(released['url'].split('?', 2).last)

    assert_equal false, released['exact']
    assert_equal ['>t-', ['6']], [query['op']['closed_on'], query['v']['closed_on']]
    assert_equal [@world.released.id.to_s], query['v']['status_id']
    assert_equal 2, released['n'] # the two that moved in the period (one created Released 10 days ago did not move)
    assert_matches_list(released.transform_keys(&:to_sym), user) # here the moves and the closings coincide
  end

  def test_waiting_stale_hold_opened_closed
    build_company
    user = login
    body = overview

    assert_equal 7, body['working']['n'] # In progress 3 and Reopened 1, In review 1, In QA 2
    assert_equal 3, body['waiting']['n']
    assert_equal 1, body['waiting_stale']['n']
    assert_equal 1, body['hold']['n']
    assert_equal 3, body['closed']['n']
    assert_equal 20, body['opened']['n'] # 21 created, one of them 40 days ago
    %w[working waiting waiting_stale hold opened closed].each do |key|
      assert body[key]['exact'], key
      assert_matches_list(body[key].transform_keys(&:to_sym), user, "#{key} differs from its list")
    end
  end

  def test_gauges
    build_company
    login
    gauges = overview['gauges']

    assert_equal 3, gauges['closed']
    assert_equal 20, gauges['opened']
    assert_equal 17, gauges['fresh'] # 18 open, one untouched for 40 days
    assert_equal 18, gauges['open']
    assert_equal 3, gauges['security_open']
    assert_equal 1, gauges['security_started']
    assert_equal 1, gauges['security_new_urgent']
    assert_equal 0, gauges['initiatives_on_time'] # the viewer can open Initiatives; none is in an active status
    assert_equal 0, gauges['initiatives_active']
  end

  def test_security_note
    build_company
    @world.ticket(tracker: @world.security, status: @world.new, created_on: @now - 12.days)
    @world.ticket(tracker: @world.security, status: @world.released, closed_on: @now - 1.day)
    user = login
    security = overview['security']

    assert_equal [@world.security.id, @world.security.name], security.values_at('tracker_id', 'tracker_name')
    assert_equal 4, security['open']['n']
    assert_equal 3, security['never_started']['n']
    assert_equal 1, security['urgent']['n']
    assert_equal 12, security['oldest_days']
    assert_equal 1, security['closed']
    %w[open never_started urgent].each { |key| assert_matches_list(security[key].transform_keys(&:to_sym), user, key) }
  end

  def test_trackers_rows_count_open_tickets_by_bucket
    build_company
    login
    rows = overview['trackers']
    task = rows.find { |r| r['id'] == @world.task.id }

    assert_equal [@world.task.id, @world.security.id, @world.bug.id], rows.map { |r| r['id'] }
    assert_equal 'Task', task['name']
    assert_equal 13, task['total']['n']
    assert_equal({ 'working' => 4, 'waiting' => 3, 'done' => 3, 'new' => 2, 'hold' => 1, 'other' => 0 }, task['counts'])
    assert_equal 2, rows.find { |r| r['id'] == @world.bug.id }['total']['n']
    assert_equal 18, rows.sum { |r| r['total']['n'] }
  end

  def test_trackers_top_seven_and_other
    nine = (1..9).map { |i| Tracker.create!(name: "Kind #{i}", default_status: @world.new) }
    @world.eng.trackers << nine
    nine.each_with_index { |tracker, i| (9 - i).times { @world.ticket(tracker: tracker, status: i == 8 ? @world.in_progress : @world.new) } }
    user = login
    rows = overview['trackers']

    assert_equal 8, rows.size
    assert_equal nine.first(7).map(&:id), rows.first(7).map { |r| r['id'] }
    other = rows.last
    assert_nil other['id']
    assert_equal 'Other 2 trackers', other['name']
    assert_equal 3, other['total']['n']
    assert_equal 2, other['counts']['new']
    assert_equal 1, other['counts']['working']
    assert_matches_list(other['total'].transform_keys(&:to_sym), user)
    assert_matches_list(rows.first['total'].transform_keys(&:to_sym), user)
  end

  def test_trackers_up_to_eight_are_all_shown
    eight = (1..8).map { |i| Tracker.create!(name: "Kind #{i}", default_status: @world.new) }
    @world.eng.trackers << eight
    eight.each { |tracker| @world.ticket(tracker: tracker) }
    login

    assert_equal eight.map(&:id).sort, overview['trackers'].map { |r| r['id'] }.sort
  end

  def test_weeks_are_monday_start_and_last_partial
    travel_to Time.utc(2026, 12, 9, 12) # a Wednesday
    @world.ticket(created_on: Time.utc(2026, 12, 7, 9))
    @world.ticket(created_on: Time.utc(2026, 12, 2, 9), status: @world.released, closed_on: Time.utc(2026, 12, 8, 9))
    @world.ticket(created_on: Time.utc(2026, 10, 20, 9))
    @world.ticket(created_on: Time.utc(2026, 10, 18, 9)) # a week too old
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, created_on: Time.utc(2026, 12, 7, 9))
    login
    weeks = overview['weeks']

    assert_equal 8, weeks.size
    assert_equal '2026-10-19', weeks.first['start']
    assert_equal '2026-12-07', weeks.last['start']
    assert(weeks.all? { |w| Date.parse(w['start']).monday? })
    assert_equal [false] * 7 + [true], weeks.map { |w| w['partial'] }
    assert_equal [1, 0, 0, 0, 0, 0, 1, 1], weeks.map { |w| w['opened'] }
    assert_equal [0, 0, 0, 0, 0, 0, 0, 1], weeks.map { |w| w['closed'] }
  end

  def test_last_week_is_complete_on_a_sunday
    travel_to Time.utc(2026, 12, 13, 12)
    login

    assert_equal false, overview['weeks'].last['partial']
    assert_equal '2026-12-07', overview['weeks'].last['start']
  end

  def test_weeks_follow_the_viewer_time_zone
    user = @world.dev
    user.pref.update!(time_zone: 'Africa/Nairobi')
    travel_to Time.utc(2026, 12, 9, 12)
    @world.ticket(created_on: Time.utc(2026, 12, 6, 22)) # 01:00 on Monday the 7th in Nairobi
    login(user)

    assert_equal [0, 1], overview['weeks'].last(2).map { |w| w['opened'] }
  end

  def test_visibility
    build_company
    @world.api.update!(inherit_members: false) # the two defects in api are now closed to the developer
    log_user('admin', 'admin')
    admin = overview

    assert_equal 18, admin['gauges']['open']
    assert_equal 4, admin['pipeline'].find { |s| s['label'] == 'In progress' }['now']['n']
    assert_equal 20, admin['gauges']['opened']
    reset!
    login(@world.dev)
    dev = overview

    assert_equal 16, dev['gauges']['open']
    assert_equal 2, dev['pipeline'].find { |s| s['label'] == 'In progress' }['now']['n']
    assert_equal 18, dev['gauges']['opened']
  end

  def test_viewer_without_memberships_gets_zeros
    build_company
    login(@world.outsider)
    body = overview

    assert_equal [0] * 7, body['pipeline'].map { |s| s['now']['n'] }
    assert_equal 7, body['pipeline'].size
    assert_equal 0, body['waiting']['n']
    assert_nil body['waiting']['url']
    assert_equal 0, body['working']['n']
    assert_equal 8, body['weeks'].size
    assert(body['weeks'].all? { |w| w['opened'].zero? && w['closed'].zero? })
    assert_empty body['trackers']
    assert_equal 0, body['gauges']['open']
    assert_equal 0, body['gauges']['fresh']
    assert_equal 0, body['security']['open']['n']
    assert_nil body['security']['oldest_days']
    assert_equal 7, body['roles'].size
    assert(body['roles'].all? { |r| r['total']['n'].zero? && r['total']['url'].nil? })
  end

  def test_initiatives_project_is_excluded
    login
    before = overview
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.new)
    @world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.released, closed_on: @now)
    move(@world.ticket(project: @world.initiatives, tracker: @world.initiative, status: @world.new), @world.in_progress)
    after = overview

    assert_equal before.except('meta'), after.except('meta')
  end

  def test_project_filter_narrows_every_number
    build_company
    login
    body = overview('project' => 'api')

    assert_equal 'api', body['meta']['project']['identifier']
    assert_equal 2, body['gauges']['open']
    assert_equal [0, 2, 0, 0, 0, 0, 0], body['pipeline'].map { |s| s['now']['n'] }
    assert_equal [@world.bug.id], body['trackers'].map { |r| r['id'] }
  end

  def test_unmapped_open_status_counts_as_other_and_empty_buckets_are_safe
    build_company
    @world.configure!('buckets' => { @world.in_progress.id.to_s => 'working' })
    login
    body = overview
    task = body['trackers'].find { |r| r['id'] == @world.task.id }

    assert_equal 18, body['gauges']['open']
    assert_equal 0, body['waiting']['n']
    assert_nil body['waiting']['url']
    assert_equal 0, body['hold']['n']
    assert_equal 13, task['counts']['other']
    assert_equal 0, task['counts']['working']
  end

  # Counting is the cost on a big install: one grouped query per figure, never one per number. The rest are
  # small lookups: about 3 per count (the viewer's groups, the subproject list) and the filter lists once; the
  # initiatives gauge adds one query on issues and about ten lookups (project, visibility, custom fields).
  # Measured on the request, where Rails' query cache answers repeated lookups: 82 queries, 17 of them on issues.
  def test_one_overview_runs_a_bounded_number_of_queries
    build_company
    @world.configure!('initiative_active_status_ids' => [@world.new.id]) # the gauge reads the initiatives too
    login
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] }
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { overview }
    on_issues = queries.grep(/FROM "issues"/)

    assert_operator on_issues.size, :<=, 17, on_issues.join("\n")
    assert_operator queries.size, :<=, 90, queries.join("\n")
  end

  def test_settings_are_parsed_once_per_request
    login
    parses = 0
    callback = ->(*, payload) { parses += 1 if payload[:sql].start_with?('SELECT 1 AS one FROM "projects"') }
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { overview }

    assert_equal 1, parses
  end
end
