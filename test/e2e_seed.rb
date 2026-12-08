# frozen_string_literal: true

# Demo data for the Playwright end-to-end tests (e2e/), loaded by bin/test SERVER=1 SEED=e2e on top of
# Redmine's fixtures. A fictional company ("Atlas") with a known password that exists only in this
# throwaway database. The numbers it produces are listed in e2e/helpers/seed.ts.
#
# It refuses to run anywhere but a development SQLite database started for the tests (E2E_SEED=1), since
# it creates users with a known password and an admin.
unless Rails.env.development? && ActiveRecord::Base.connection.adapter_name.match?(/sqlite/i) && ENV['E2E_SEED'] == '1'
  abort 'e2e_seed.rb refused: it only runs in development on SQLite with E2E_SEED=1 (bin/test SEED=e2e)'
end

module GlanceE2eSeed
  PASSWORD = 'demo-pass-123' # test credential, fictional, demo DB only
  BULK_NEW = 1234            # tickets in the New stage (the rest of them are listed one by one below)
  LONG_SUBJECT = 'Unify the reporting, reconciliation and settlement exports into one shared export pipeline'

  PEOPLE = {
    mira: ['Mira Lund', :leads, true], teo: ['Teo Marin', :devs], kai: ['Kai Moreau', :devs],
    luz: ['Luz Herrera', :devs], ines: ['Ines Duarte', :qa], omar: ['Omar Selim', :ops],
    rafa: ['Rafa Okoye', :csd], noor: ['Noor Haddad', :pms], sol: ['Sol Varga', nil], zed: ['Zed Quill', nil]
  }.freeze
  GROUPS = { leads: 'Leads', devs: 'Developers', qa: 'Quality', ops: 'Operations', csd: 'Customer support', pms: 'Product' }.freeze
  SUBJECTS = [
    'Retry failed webhooks with backoff', 'Show the refund reason on the receipt', 'Rate limit the lookup endpoint',
    'Fix rounding on split payments', 'Export settlements as CSV', 'Add idempotency keys to charges',
    'Localise the checkout errors', 'Cache the currency table', 'Handle a declined card without a reload',
    'Mask account numbers in logs', 'Paginate the payments list', 'Sort customers by last payment',
    'Validate IBAN on input', 'Move the receipt mail to a queue', 'Fewer queries on the invoice page',
    'Retry the nightly sync', 'Document the payout API', 'Show time zones on reports',
    'Warn before a large refund', 'Fix focus order in the pay form'
  ].freeze

  # The status a ticket most likely came from (nil: untouched since it was created).
  PREVIOUS = { new: nil, in_progress: :new, in_review: :in_progress, in_qa: :in_review, done: :in_qa, released: :done,
               closed: :done, feedback: :in_progress, blocked: :in_progress, on_hold: :in_progress }.freeze

  # initiative => days ago of notes made before the 7-day period
  OLD_NOTES = { 'Payments platform migration' => [12, 20], 'Mobile SDK refresh' => [25], 'Checkout redesign' => [15] }.freeze

  module_function

  def run
    return puts('e2e seed already loaded') if Project.exists?(identifier: 'atlas')

    ActionMailer::Base.perform_deliveries = false
    # no mail threads: a background mailer (the admin security notice) would hold SQLite's lock against the seed
    ActiveJob::Base.queue_adapter = :inline
    Setting.notified_events = []
    Setting.cross_project_subtasks = 'system'
    @subject_index = -1
    build_statuses_and_trackers
    build_projects
    build_people
    build_fields
    tickets
    security_tasks
    release_history
    initiatives
    bulk_new
    configure
    puts "e2e seed ok: #{Issue.count} tickets, #{User.where(login: PEOPLE.keys.map(&:to_s)).count} people, project atlas"
  end

  # --- structure ---

  def build_statuses_and_trackers
    @st = {}
    { new: ['New', false], in_progress: ['In Progress', false], in_review: ['In Review', false],
      in_qa: ['In QA', false], in_uat: ['In UAT', false], reopened: ['Reopened', false],
      feedback: ['Feedback', false], blocked: ['Blocked', false], on_hold: ['On Hold', false],
      done: ['Done', false], released: ['Released', true], closed: ['Closed', true], rejected: ['Rejected', true],
      active: ['Active', false], live: ['Live', false], planned: ['Planned', false], completed: ['Completed', true] }.each do |key, (name, closed)|
      @st[key] = IssueStatus.find_by(name: name) || IssueStatus.create!(name: name, is_closed: closed)
    end
    @tr = {}
    { task: 'Task', bug: 'Bug', feature: 'Feature request', story: 'Story', improvement: 'Improvement',
      support: 'Support request', epic: 'Epic', spike: 'Spike', security: 'Security task', initiative: 'Initiative' }.each do |key, name|
      @tr[key] = Tracker.find_by(name: name) || Tracker.create!(name: name, default_status: @st[:new])
    end
    @pr = IssuePriority.where(type: 'IssuePriority').index_by(&:name)
    @urgent = [@pr['Urgent'], @pr['Immediate']]
  end

  def build_projects
    make = lambda do |name, identifier, **attrs|
      Project.create!(name: name, identifier: identifier, is_public: false, tracker_ids: @tr.values.map(&:id),
                      enabled_module_names: %w[issue_tracking], **attrs)
    end
    atlas = make.call('Atlas', 'atlas')
    @pj = { atlas: atlas }
    { api: ['Atlas API', 'atlas-api'], web: ['Atlas Web', 'atlas-web'], initiatives: ['Initiatives', 'initiatives'] }.each do |key, (name, identifier)|
      @pj[key] = make.call(name, identifier, parent: atlas, inherit_members: true)
    end
    atlas.reload # its tree position changed when the children were added
  end

  def build_people
    @groups = GROUPS.to_h { |key, name| [key, Group.create!(lastname: name)] }
    @us = PEOPLE.to_h do |login, (name, group, admin)|
      first, last = name.split
      user = User.new(login: login.to_s, firstname: first, lastname: last, mail: "#{login}@demo.invalid", language: 'en')
      user.password = user.password_confirmation = PASSWORD
      user.must_change_passwd = false
      user.admin = true if admin
      user.save!
      @groups[group].users << user if group
      [login, user]
    end
    role = Role.create!(name: 'Demo member', permissions: %i[view_issues], issues_visibility: 'all')
    @groups.each_value { |group| Member.create!(project: @pj[:atlas], principal: group, roles: [role]) }
    Member.create!(project: @pj[:atlas], principal: @us[:sol], roles: [role])
  end

  def build_fields
    lists = { stage: %w[Discovery Build Rollout Live], next_stage: %w[Discovery Build Rollout Live],
              health: ['Healthy', 'At Risk', 'Critical'], impact: %w[Low Medium High] }
    @cf = lists.to_h do |key, values|
      [key, IssueCustomField.create!(name: key.to_s.humanize, field_format: 'list', possible_values: values, is_for_all: true,
                                     visible: true, tracker_ids: [@tr[:initiative].id])]
    end
    @cf[:target] = IssueCustomField.create!(name: 'Target date', field_format: 'date', is_for_all: true, visible: true,
                                            tracker_ids: [@tr[:initiative].id])
    @cf[:owner] = IssueCustomField.create!(name: 'Owner', field_format: 'user', is_for_all: true, visible: true,
                                           tracker_ids: [@tr[:initiative].id])
  end

  # --- tickets ---

  # Noon of the day `days` ago (plus minutes): far from midnight, so a test that runs at any hour sees the same
  # tickets inside "last 7 days" and "last 30 days".
  def ago(days, minutes = 0)
    Time.current.beginning_of_day - days.days + 12.hours + minutes.minutes
  end

  def subject
    SUBJECTS[(@subject_index += 1) % SUBJECTS.size]
  end

  # One ticket. `age`: days since it was created; `touched`: days since its last change (its history entry
  # `from` -> status, made by `by`, the assignee unless said); `from: nil` means nobody touched it.
  def ticket(project, status, who = nil, tracker: :task, priority: 'Normal', age: 40, touched: 2, from: :new, by: nil,
             parent: nil, title: nil, values: {})
    issue = Issue.new(project: @pj[project], tracker: @tr[tracker], status: @st[status], author: @us[:mira], priority: @pr[priority],
                      assigned_to: who && @us[who], subject: title || subject)
    issue.parent_issue_id = parent.id if parent
    issue.custom_field_values = values.to_h { |key, value| [@cf[key].id.to_s, value] } if values.any?
    issue.save!
    updated = from ? ago(touched) : ago(age)
    dates = { created_on: ago(age), updated_on: updated }
    dates[:closed_on] = updated if @st[status].is_closed
    Issue.where(id: issue.id).update_all(dates)
    entry(issue, by || who || :mira, touched, status: [from, status]) if from
    issue.reload
  end

  # A history entry: a status change, an assignee change, a note.
  def entry(issue, who, days, minutes = 0, status: nil, assignee: nil, notes: nil)
    journal = Journal.new(journalized: issue, user: @us[who], notes: notes)
    if status
      journal.details << JournalDetail.new(property: 'attr', prop_key: 'status_id', old_value: @st[status[0]].id.to_s,
                                           value: @st[status[1]].id.to_s)
    end
    if assignee
      journal.details << JournalDetail.new(property: 'attr', prop_key: 'assigned_to_id', old_value: @us[assignee[0]].id.to_s,
                                           value: @us[assignee[1]].id.to_s)
    end
    journal.save!
    Journal.where(id: journal.id).update_all(created_on: ago(days, minutes))
    journal
  end

  # The open tickets of the two projects, by stage, one person at a time (touched = days since the last change).
  # Trackers rotate so every stage shows a mix.
  def tickets
    mix = %i[task bug task feature story task bug improvement support task]
    n = -1
    add = lambda do |status, who, touched, project: nil, **options|
      n += 1
      ticket(project || (n.even? ? :api : :web), status, who, tracker: mix[n % mix.size], touched: touched, **options)
    end
    { teo: [1, 2, 3, 4, 33], kai: [1, 2, 3, 6], luz: [1, 2, 5], omar: [2], noor: [4], sol: [2] }.each do |who, days|
      days.each { |touched| add.call(:in_progress, who, touched, age: touched + 14) }
    end
    { kai: 2, luz: 3, teo: 5 }.each { |who, touched| add.call(:reopened, who, touched, from: :done) }
    { teo: [1, 3], kai: [2, 4], luz: [2], mira: [5] }.each do |who, days|
      days.each { |touched| add.call(:in_review, who, touched, from: :in_progress) }
    end
    { ines: [1, 2, 2, 6], rafa: [3] }.each do |who, days|
      days.each { |touched| add.call(:in_qa, who, touched, from: :in_review) }
    end
    [1, 4].each { |touched| add.call(:in_uat, :noor, touched, project: :api, from: :in_qa) }
    { luz: [2, 3, 5], kai: [4, 6], teo: [12, 20], noor: [14, 25], mira: [8, 9, 27] }.each do |who, days|
      days.each { |touched| add.call(:done, who, touched, from: :in_qa, age: touched + 20) }
    end
    # waiting: some of them untouched for 40+ days
    { rafa: [45, 52, 3, 6], noor: [41, 48, 4], teo: [44], ines: [2], sol: [5] }.each do |who, days|
      days.each { |touched| add.call(:feedback, who, touched, from: :in_progress, age: touched + 30) }
    end
    { omar: [50, 3], kai: [8] }.each do |who, days|
      days.each { |touched| add.call(:blocked, who, touched, from: :in_progress, age: touched + 30) }
    end
    [[:noor, 20], [:noor, 35], [:mira, 60], [nil, 90]].each { |who, touched| add.call(:on_hold, who, touched, from: :in_progress, age: touched + 30) }
    # not started, with a person
    [[:noor, 5], [:noor, 12], [:noor, 60], [:teo, 3], [:luz, 10], [:sol, 9]].each do |who, age|
      add.call(:new, who, age, from: nil, age: age)
    end
    # closed in the last days (Rejected too: closed, but not finished), and two long ago
    [[:teo, 2, :closed], [:rafa, 3, :closed], [:rafa, 4, :closed], [:noor, 5, :closed], [:ines, 4, :rejected]].each do |who, touched, status|
      add.call(status, who, touched, from: :feedback, age: touched + 25)
    end
    [[:kai, 35], [:luz, 40]].each { |who, touched| add.call(:closed, who, touched, from: :done, age: touched + 30) }
  end

  def security_tasks
    [['Urgent', 15], ['Immediate', 40], ['Urgent', 25], ['Immediate', 120], ['Normal', 60], ['Normal', 33]].each_with_index do |(priority, age), i|
      ticket(i.even? ? :api : :web, :new, nil, tracker: :security, priority: priority, age: age, from: nil, title: "Review session handling in service #{i + 1}")
    end
    ticket(:api, :in_progress, :teo, tracker: :security, priority: 'Immediate', age: 20, touched: 2, title: 'Rotate signing keys')
    ticket(:web, :in_progress, :kai, tracker: :security, age: 18, touched: 5, title: 'Tighten the content security policy')
    ticket(:api, :feedback, :rafa, tracker: :security, age: 30, touched: 7, from: :in_progress, title: 'Confirm the pen test fixes')
    ticket(:web, :done, :omar, tracker: :security, age: 35, touched: 10, from: :in_qa, title: 'Patch the image library')
    ticket(:api, :closed, :omar, tracker: :security, age: 28, touched: 3, from: :in_progress, title: 'Remove an unused admin route')
  end

  # Tickets released in the last days, with the history that shows who gets the credit. `teo` moved the first one to
  # Done while it was his; `mira` then took it over and released it.
  def release_history
    special = ticket(:api, :released, :mira, age: 20, touched: 1, from: nil, title: 'Support partial captures')
    entry(special, :teo, 3, status: %i[in_qa done])
    entry(special, :mira, 1, 0, assignee: %i[teo mira])
    entry(special, :mira, 1, 5, status: %i[done released])
    Issue.where(id: special.id).update_all(updated_on: ago(1, 5), closed_on: ago(1, 5))

    # Done 9 days ago by kai, then given to mira, who released it 2 days ago: credit follows the period
    two = ticket(:web, :released, :mira, age: 25, touched: 2, from: nil, title: 'Show the payout date')
    entry(two, :kai, 9, status: %i[in_qa done])
    entry(two, :mira, 3, assignee: %i[kai mira])
    entry(two, :mira, 2, status: %i[done released])
    Issue.where(id: two.id).update_all(updated_on: ago(2), closed_on: ago(2))

    [[:luz, 5], [:kai, 4], [:luz, 6]].each_with_index do |(who, done_days), i|
      issue = ticket(i.even? ? :api : :web, :released, who, age: 22, touched: 2, from: nil)
      entry(issue, who, done_days, status: %i[in_qa done])
      entry(issue, :mira, 2, status: %i[done released])
      Issue.where(id: issue.id).update_all(updated_on: ago(2), closed_on: ago(2))
    end
    # earlier releases: in the 30-day period only
    [[:teo, 14, 12], [:kai, 18, 16], [:luz, 22, 20]].each_with_index do |(who, done_days, released_days), i|
      issue = ticket(i.even? ? :web : :api, :released, who, age: 40, touched: released_days, from: nil)
      entry(issue, who, done_days, status: %i[in_qa done])
      entry(issue, :mira, released_days, status: %i[done released])
      Issue.where(id: issue.id).update_all(updated_on: ago(released_days), closed_on: ago(released_days))
    end
  end

  # --- initiatives ---

  def initiatives
    Setting.cross_project_subtasks = 'system'
    raise "the long subject must be 90 characters, it is #{LONG_SUBJECT.size}" unless LONG_SUBJECT.size == 90

    list = [
      ['Payments platform migration', :active, :teo, 'High', %w[Build Rollout], 'Healthy', 30,
       [%i[in_progress teo api], %i[in_progress kai web], %i[in_review luz api], %i[done luz web], %i[new nil api], %i[closed rafa web]]],
      ['Mobile SDK refresh', :active, :kai, 'Medium', %w[Build Rollout], 'Healthy', -45, # late, still marked Healthy
       [%i[in_progress kai api], %i[in_qa ines web], %i[feedback rafa api], %i[new nil web]]],
      ['Checkout redesign', :active, :noor, 'High', %w[Discovery Build], 'At Risk', -100,
       [%i[in_progress luz web], %i[blocked omar web], %i[new nil web]]],
      [LONG_SUBJECT, :active, :mira, 'Low', %w[Discovery Build], 'At Risk', 75,
       [%i[in_progress teo api], %i[done kai web], %i[on_hold noor api]]],
      ['Fraud rules engine', :in_review, :teo, 'High', %w[Rollout Live], 'Healthy', 10,
       [%i[in_review teo api], %i[in_review luz api], %i[in_qa ines api], %i[done kai api], %i[released luz web]]],
      ['Unified status page', :live, :luz, 'Medium', %w[Live Live], 'Healthy', -20,
       [%i[released kai web], %i[released luz api], %i[released teo web], %i[closed rafa web], %i[closed luz api], %i[done teo api],
        %i[released kai api], %i[closed omar web]]],
      ['Self-serve onboarding', :planned, nil, nil, [nil, nil], nil, nil, []], # no children, no target, no health
      ['Partner portal', :planned, :noor, 'Medium', [nil, 'Discovery'], nil, 120, [%i[new nil web], %i[new nil api]]],
      ['Regional expansion', :blocked, :noor, 'High', %w[Discovery Build], 'Critical', 5, [%i[blocked omar api], %i[blocked kai web]]],
      ['Legacy API retirement', :completed, :omar, 'Low', %w[Live Live], 'Healthy', -60,
       [%i[closed teo api], %i[closed kai api], %i[released luz api], %i[released teo api], %i[closed omar web]]]
    ]
    list.each_with_index do |(title, status, owner, impact, (stage, next_stage), health, target_days, children), i|
      values = { stage: stage, next_stage: next_stage, health: health, impact: impact,
                 target: target_days && (Date.current + target_days).iso8601, owner: owner && @us[owner].id.to_s }.compact
      initiative = ticket(:initiatives, status, nil, tracker: :initiative, title: title, age: 150 - (i * 5), touched: 30,
                                                      from: nil, values: values)
      children.each_with_index do |(child_status, who, project), j|
        who = nil if who == :nil
        touched = 1 + ((i + j) % 6)
        child = ticket(project, child_status, who, parent: initiative, age: touched + 20, touched: touched,
                                                   from: PREVIOUS[child_status])
        entry(child, who || :mira, touched + 1, notes: 'Checked with the team.') if (i + j).even?
      end
      # a note on the initiative itself now and then, and older ones that only the 30-day period counts
      (i % 3).times { |k| entry(initiative, owner || :mira, 1 + k, 3, notes: 'Weekly update.') }
      entry(initiative, owner || :mira, 5, 3, notes: 'Scope change.') if title == 'Mobile SDK refresh' # no two initiatives tie on updates
      OLD_NOTES.fetch(title, []).each { |days| entry(initiative, owner || :mira, days, 3, notes: 'Earlier update.') }
    end
  end

  # --- the big stage ---

  # Tickets nobody has touched, in bulk (one insert): the New stage reaches BULK_NEW with the ones above.
  def bulk_new
    have = Issue.where(project_id: [@pj[:api].id, @pj[:web].id, @pj[:atlas].id], status_id: @st[:new].id).count
    spread = %i[task task task task bug bug bug feature story improvement support epic spike].map { |key| @tr[key].id }
    priorities = [@pr['Normal'], @pr['Normal'], @pr['Normal'], @pr['High'], @pr['Low']].map(&:id)
    rows = Array.new(BULK_NEW - have) do |i|
      at = ago((i * 37) % 75 + 1)
      { project_id: i.even? ? @pj[:api].id : @pj[:web].id, tracker_id: spread[i % spread.size], subject: "Backlog item #{i + 1}",
        status_id: @st[:new].id, priority_id: priorities[i % priorities.size], author_id: @us[:mira].id, created_on: at,
        updated_on: at, done_ratio: 0, is_private: false, lock_version: 0 }
    end
    rows.each_slice(200) { |slice| Issue.insert_all(slice, record_timestamps: false) }
    Issue.where(root_id: nil).update_all('root_id = id, lft = 1, rgt = 2')
  end

  # --- Glance settings ---

  def configure
    s = @st
    config = {
      'root_project_id' => @pj[:atlas].id, 'initiatives_project_id' => @pj[:initiatives].id,
      'buckets' => {
        s[:new] => 'new', s[:in_progress] => 'working', s[:in_review] => 'working', s[:in_qa] => 'working',
        s[:in_uat] => 'working', s[:reopened] => 'working', s[:feedback] => 'waiting', s[:blocked] => 'waiting',
        s[:on_hold] => 'hold', s[:done] => 'done'
      }.transform_keys { |status| status.id.to_s },
      'pipeline' => [
        { 'label' => 'New', 'status_ids' => [s[:new].id] },
        { 'label' => 'In Progress', 'status_ids' => [s[:in_progress].id, s[:reopened].id] },
        { 'label' => 'In Review', 'status_ids' => [s[:in_review].id] },
        { 'label' => 'In QA', 'status_ids' => [s[:in_qa].id] },
        { 'label' => 'In UAT', 'status_ids' => [s[:in_uat].id], 'new' => true },
        { 'label' => 'Done', 'status_ids' => [s[:done].id] }
      ],
      'released_status_id' => s[:released].id,
      'finished_status_ids' => [s[:done].id, s[:released].id, s[:closed].id],
      'security_tracker_id' => @tr[:security].id, 'urgent_priority_ids' => @urgent.map(&:id),
      'roles' => [
        { 'key' => 'leads', 'label' => 'Leads', 'group_ids' => [@groups[:leads].id], 'position' => 6 },
        { 'key' => 'devops', 'label' => 'DevOps', 'group_ids' => [@groups[:ops].id], 'position' => 4 },
        { 'key' => 'qa', 'label' => 'QA', 'group_ids' => [@groups[:qa].id], 'position' => 3 },
        { 'key' => 'csd', 'label' => 'CSD', 'group_ids' => [@groups[:csd].id], 'position' => 5 },
        { 'key' => 'pms', 'label' => 'PMs', 'group_ids' => [@groups[:pms].id], 'position' => 2 },
        { 'key' => 'devs', 'label' => 'Developers', 'group_ids' => [@groups[:devs].id], 'position' => 1 }
      ],
      'initiative_fields' => @cf.transform_keys(&:to_s).transform_values(&:id),
      'initiative_groups' => %i[active live in_review planned blocked completed].map { |key| s[key].id },
      'initiative_active_status_ids' => [s[:active].id, s[:in_review].id],
      'health_values' => { 'healthy' => 'Healthy', 'at_risk' => 'At Risk', 'critical' => 'Critical' },
      'cache_minutes' => 5, 'team_min_open' => 3
    }
    Setting.plugin_glance = { 'config' => JSON.pretty_generate(config) }
    Setting.clear_cache
  end
end

GlanceE2eSeed.run
