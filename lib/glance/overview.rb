# frozen_string_literal: true

module Glance
  # The Overview page's numbers for one viewer and period, in the shape of the API's Overview type
  # (`roles` are the Team's; the initiative gauge comes from Initiatives).
  #
  # Exact numbers come from Filter (Redmine's own IssueQuery, so each opens the list it counts) through a few
  # grouped queries: tickets per status (all, and the untouched ones), and per tracker (open, then per bucket).
  # Status changes and the weekly series come from History.
  class Overview
    BUCKETS = Settings::BUCKET_NAMES
    STALE_DAYS = Tallies::STALE_DAYS
    MAX_TRACKERS = 7

    def initialize(scope)
      @scope = scope
      @settings = scope.settings
      @history = History.new(scope)
      @tallies = Tallies.for(scope)
    end

    def to_h
      {
        meta: @scope.meta,
        pipeline: pipeline,
        working: bucket_num(:working, status_counts),
        waiting: bucket_num(:waiting, status_counts),
        waiting_stale: bucket_num(:waiting, stale_counts, 'updated_on' => ['<t-', [STALE_DAYS]]),
        hold: bucket_num(:hold, status_counts),
        opened: opened,
        closed: closed,
        gauges: gauges,
        weeks: @history.weekly(weeks: 8),
        trackers: trackers,
        security: security,
        roles: Team.new(@scope).roles
      }
    end

    private

    def filter(filters)
      Filter.new(@scope, filters)
    end

    def sum(counts, ids)
      ids.sum { |id| counts.fetch(id, 0) }
    end

    # Tickets per status, every status (open or closed), so a stage may be any status. Summed from the
    # per-assignee counts the Team reads too (one query for both).
    def status_counts
      @status_counts ||= @tallies.by_status(@tallies.all)
    end

    # The same for the tickets untouched for STALE_DAYS or more.
    def stale_counts
      @stale_counts ||= @tallies.by_status(@tallies.stale)
    end

    def open_status_ids
      @scope.open_status_ids
    end

    def bucket_num(bucket, counts, extra = {})
      ids = @settings.statuses_in(bucket)
      filter({ 'status_id' => ['=', ids] }.merge(extra)).num(sum(counts, ids))
    end

    def opened
      @opened ||= filter('created_on' => @scope.period).num
    end

    def closed
      @closed ||= filter('closed_on' => @scope.period).num
    end

    # One entry per configured stage, then Released, whose number is the moves into it in the period.
    def pipeline
      groups = @settings.pipeline.map { |stage| stage[:status_ids] }
      released = @settings.released_status_id
      groups << [released] if released
      moves = @history.moves_into_each(groups)

      stages = @settings.pipeline.each_with_index.map { |stage, index| stage_for(stage, moves[index]) }
      stages << released_stage(released, moves.last) if released
      stages
    end

    def stage_for(stage, moved)
      ids = stage[:status_ids]
      list = filter('status_id' => ['=', ids])
      {
        label: stage[:label],
        # the stage's colour: the bucket of its first status
        kind: @settings.bucket_for(ids.first).to_s,
        tag_new: stage[:new],
        now: list.num(sum(status_counts, ids)),
        moved_in: list.num(moved, exact: false),
        # a stage's first status is its own; any others are tickets sent back into it
        reopened: ids.size > 1 ? sum(status_counts, ids.drop(1)) : nil
      }
    end

    def released_stage(status_id, moved)
      # no list shows "moved into Released": the nearest is the Released tickets closed in the period
      list = filter('status_id' => ['=', [status_id]], 'closed_on' => @scope.period)
      { label: I18n.t('glance.overview.released'), kind: 'released', tag_new: false, now: list.num(moved, exact: false),
        moved_in: nil, reopened: nil }
    end

    def gauges
      open = sum(status_counts, open_status_ids)
      security = security_counts
      {
        closed: closed[:n], opened: opened[:n], open: open, fresh: open - sum(stale_counts, open_status_ids),
        security_started: security[:open] - security[:new], security_open: security[:open],
        security_new_urgent: security[:urgent_new],
        initiatives_active: initiatives&.fetch(:active), initiatives_on_time: initiatives&.fetch(:on_time),
        initiatives_late: initiatives&.fetch(:late), initiatives_no_target: initiatives&.fetch(:no_target)
      }
    end

    # The active initiatives by timing (see Initiatives#timing_counts), nil when the viewer cannot open the
    # Initiatives project.
    def initiatives
      @scope.shared(:initiative_counts) { Initiatives.new(@scope).timing_counts }
    end

    # Open tickets per tracker.
    def tracker_totals
      @tracker_totals ||= filter('status_id' => ['o']).count_by('tracker')
    end

    # Per bucket, tickets per tracker (one grouped query a bucket; a bucket with no status costs none).
    def tracker_buckets
      @tracker_buckets ||= BUCKETS.to_h do |bucket|
        [bucket, filter('status_id' => ['=', @settings.statuses_in(bucket)]).count_by('tracker')]
      end
    end

    # The biggest trackers, then "Other N trackers" for the rest (a lone eighth tracker is shown by name).
    def trackers
      totals = tracker_totals.select { |_id, n| n.positive? }
      names = totals.empty? ? {} : Tracker.where(id: totals.keys).pluck(:id, :name).to_h
      ranked = totals.sort_by { |id, n| [-n, names[id].to_s] }
      shown, rest = ranked.size > MAX_TRACKERS + 1 ? [ranked.first(MAX_TRACKERS), ranked.drop(MAX_TRACKERS)] : [ranked, []]

      rows = shown.map { |id, n| tracker_row(id, names[id], [id], n) }
      if rest.any?
        rows << tracker_row(nil, I18n.t('glance.overview.other_trackers', count: rest.size), rest.map(&:first), rest.sum(&:last))
      end
      rows
    end

    def tracker_row(id, name, ids, total)
      counts = BUCKETS.to_h { |bucket| [bucket, sum(tracker_buckets[bucket], ids)] }
      counts[:other] = [total - counts.values.sum, 0].max
      { id: id, name: name, counts: counts,
        total: filter('tracker_id' => ['=', ids], 'status_id' => ['o']).num(total) }
    end

    # The Security task note; nil when no tracker is set. Zeros for a viewer who can open none.
    def security
      id = @settings.security_tracker_id
      return unless id

      counts = security_counts
      tracker = { 'tracker_id' => ['=', [id]] }
      {
        tracker_id: id, tracker_name: Tracker.find_by(id: id)&.name,
        open: filter(tracker.merge('status_id' => ['o'])).num(counts[:open]),
        never_started: filter(tracker.merge('status_id' => ['=', @settings.statuses_in(:new)])).num(counts[:new]),
        urgent: filter(urgent_filters(id)).num(counts[:urgent]),
        oldest_days: @history.oldest_open_days(id),
        closed: filter(tracker.merge('closed_on' => @scope.period)).count
      }
    end

    def urgent_filters(tracker_id)
      { 'tracker_id' => ['=', [tracker_id]], 'priority_id' => ['=', @settings.urgent_priority_ids], 'status_id' => ['o'] }
    end

    # Open security tasks, those in New, those Urgent, those both: from the tracker counts and one more query.
    def security_counts
      @security_counts ||= begin
        id = @settings.security_tracker_id
        if id
          urgent = filter(urgent_filters(id)).count_by('status')
          { open: tracker_totals.fetch(id, 0), new: tracker_buckets[:new].fetch(id, 0),
            urgent: urgent.values.sum, urgent_new: sum(urgent, @settings.statuses_in(:new)) }
        else
          { open: 0, new: 0, urgent: 0, urgent_new: 0 }
        end
      end
    end
  end
end
