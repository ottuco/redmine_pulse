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
      { meta: @scope.meta, roles: roles, people: people, unmapped: unmapped }
    end

    # One row per role in display order (by position, 'other' last).
    def roles
      @roles ||= @role_map.display_order.map { |key| role_row(key) }
    end

    # People (users, not groups) with at least `team_min_open` open tickets, the most worked on first.
    def people
      @people ||= begin
        busy = open_counts.select { |_id, counts| counts.values.sum >= @settings.team_min_open }.keys
        User.active.where(id: busy).map { |user| person(user) }.sort_by do |row|
          [-row[:counts][:working], -row[:counts].values.sum, row[:name]]
        end
      end
    end

    # How many active people are in no role group.
    def unmapped
      member_ids(Roles::OTHER).size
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

    def member_ids(key)
      (@member_ids ||= {})[key] ||= @role_map.user_ids(key)
    end

    def role_row(key)
      ids = member_ids(key)
      counts = BUCKETS.to_h { |bucket| [bucket, ids.sum { |id| open_counts.dig(id, bucket) || 0 }] }
      # people in no role group are many and mostly idle: their link lists only those with an open ticket
      listed = key == Roles::OTHER ? ids.select { |id| open_counts.key?(id) } : ids
      {
        key: key, label: @role_map.label(key), people: ids.size, counts: counts,
        total: filter('assigned_to_id' => ['=', listed], 'status_id' => ['o']).num(counts.values.sum),
        finished: ids.sum { |id| finished_counts.fetch(id, 0) },
        stale_30d: ids.sum { |id| stale_counts.fetch(id, 0) }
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
