# frozen_string_literal: true

module Pulse
  # The Team page's numbers for one viewer and period, in the shape of the API's Team type: one row per role
  # (also the Overview's `roles`), and the people with enough open tickets.
  #
  # Open tickets per person and status, and the untouched ones, are two grouped queries (Tallies); finished
  # tickets come from the history (History#finished). Nothing runs per person or per role.
  class Team
    BUCKETS = (Settings::BUCKETS.map(&:to_sym) + [:other]).freeze

    def initialize(scope)
      @scope = scope
      @settings = scope.settings
      @role_map = Roles.new(@settings)
    end

    def to_h
      { meta: @scope.meta, roles: roles, everyone: everyone, people: people, unmapped: unmapped }
    end

    # The same row over the union of every role's people (key 'everyone'): the Team page's totals when no role is
    # chosen. Its numbers are the roles' sums and its links list all those people as assignees.
    def everyone
      @everyone ||= begin
        keys = @role_map.display_order
        ids = keys.flat_map { |key| role_ids(key) }.uniq
        listed = keys.flat_map { |key| listed_ids(key) }.uniq
        role_row('everyone', ids, listed, people: roles.sum { |row| row[:people] })
      end
    end

    # One row per role in display order (by position, 'other' last).
    def roles
      @roles ||= @role_map.display_order.map { |key| role_row(key) }
    end

    # People (users, not groups, locked ones too) with at least `team_min_open` open tickets, the most worked
    # on first.
    def people
      @people ||= begin
        busy = open_counts.select { |_id, counts| counts.values.sum >= @settings.team_min_open }.keys
        User.where(id: busy).map { |user| person(user) }.sort_by do |row|
          [-row[:counts][:working], -row[:counts].values.sum, row[:name]]
        end
      end
    end

    # How many people in no role group hold an open ticket the viewer can see.
    def unmapped
      unmapped_ids.size
    end

    private

    def filter(filters)
      Filter.new(@scope, filters)
    end

    def tallies
      @tallies ||= Tallies.for(@scope)
    end

    def open_status_ids
      @open_status_ids ||= @scope.shared(:open_status_ids) { IssueStatus.where(is_closed: false).pluck(:id).to_set }
    end

    # { user id => { bucket => open tickets } }, every user with an open ticket.
    def open_counts
      @open_counts ||= tallies.all.each_with_object({}) do |((user_id, status_id), n), result|
        next unless user_id && open_status_ids.include?(status_id)

        counts = (result[user_id] ||= BUCKETS.to_h { |bucket| [bucket, 0] })
        counts[@settings.bucket_for(status_id)] += n
      end
    end

    # { user id => open tickets untouched for 30 days or more }
    def stale_counts
      @stale_counts ||= tallies.stale.each_with_object(Hash.new(0)) do |((user_id, status_id), n), result|
        result[user_id] += n if user_id && open_status_ids.include?(status_id)
      end
    end

    # { user id => tickets finished in the period }
    def finished_counts
      @finished_counts ||= History.new(@scope).finished
    end

    # The users (any status, not groups) holding an open ticket or credited with a finished one.
    def known_ids
      @known_ids ||= User.where(id: open_counts.keys | finished_counts.keys).pluck(:id)
    end

    # Users in no role group holding an open ticket: the Other role's people.
    def unmapped_ids
      @unmapped_ids ||= @role_map.user_ids(Roles::OTHER, among: known_ids.select { |id| open_counts.key?(id) })
    end

    # Everyone whose numbers belong to the role: all the users of a mapped role (locked ones too), for Other
    # those in no role group with an open or finished ticket.
    def role_ids(key)
      key == Roles::OTHER ? @role_map.user_ids(key, among: known_ids) : @role_map.user_ids(key)
    end

    # A mapped role's people are its active group members; Other's are those holding an open ticket.
    def people_in(key)
      key == Roles::OTHER ? unmapped_ids.size : @role_map.user_ids(key, active: true).size
    end

    # The people a role's links list one by one: only the ones with an open ticket can be in a list, and for
    # Other (which could be hundreds of idle accounts) only those are named.
    def listed_ids(key)
      key == Roles::OTHER ? unmapped_ids : role_ids(key)
    end

    def role_row(key, ids = role_ids(key), listed = listed_ids(key), people: people_in(key))
      counts = BUCKETS.to_h { |bucket| [bucket, ids.sum { |id| open_counts.dig(id, bucket) || 0 }] }
      mine = { 'assigned_to_id' => ['=', listed] }
      {
        key: key, label: key == 'everyone' ? I18n.t('pulse.roles.everyone') : @role_map.label(key), people: people, counts: counts,
        total: filter(mine.merge('status_id' => ['o'])).num(counts.values.sum),
        working: bucket_num(mine, :working, counts),
        waiting: bucket_num(mine, :waiting, counts),
        # as a person's: the nearest list is the tickets in those statuses touched in the period
        finished: filter('assigned_to_id' => ['=', ids], 'status_id' => ['=', @settings.finished_status_ids],
                         'updated_on' => ['>t-', [@scope.days - 1]]).num(ids.sum { |id| finished_counts.fetch(id, 0) }, exact: false),
        stale_30d: filter(mine.merge('status_id' => ['o'], 'updated_on' => ['<t-', [Tallies::STALE_DAYS]]))
          .num(ids.sum { |id| stale_counts.fetch(id, 0) })
      }
    end

    def person(user)
      counts = open_counts[user.id]
      mine = { 'assigned_to_id' => ['=', [user.id]] }
      {
        id: user.id, name: user.name, role: @role_map.role_of(user.id), me: user.id == @scope.user.id, counts: counts,
        working: bucket_num(mine, :working, counts),
        waiting: bucket_num(mine, :waiting, counts),
        # no list shows "finished": the nearest is the person's tickets in those statuses touched in the period
        finished: filter(mine.merge('status_id' => ['=', @settings.finished_status_ids],
                                    'updated_on' => ['>t-', [@scope.days - 1]])).num(finished_counts.fetch(user.id, 0), exact: false),
        stale_30d: filter(mine.merge('status_id' => ['o'], 'updated_on' => ['<t-', [Tallies::STALE_DAYS]]))
          .num(stale_counts.fetch(user.id, 0))
      }
    end

    def bucket_num(mine, bucket, counts)
      filter(mine.merge('status_id' => ['=', @settings.statuses_in(bucket)])).num(counts[bucket])
    end
  end
end
