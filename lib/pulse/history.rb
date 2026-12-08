# frozen_string_literal: true

module Pulse
  # Numbers read from the tickets' history, which no issue-list filter can give exactly: status changes
  # (journal details) in the period, and opened and closed per week. SQL over the tickets the viewer can open
  # (Issue.visible) in the scope's projects, the same set the issue lists show.
  class History
    def initialize(scope)
      @scope = scope
    end

    # Tickets that changed status to one of `status_ids` during the period (a ticket counts once, however
    # many times it moved there).
    def moves_into(status_ids)
      moves_into_each([status_ids]).first
    end

    # The same for several groups of statuses in one query: one number per group, in order.
    def moves_into_each(groups)
      groups = groups.map { |ids| ids.map(&:to_i) }
      columns = groups.each_with_index.filter_map do |ids, index|
        next if ids.empty?

        sql(["COUNT(DISTINCT CASE WHEN journal_details.value IN (?) THEN journals.journalized_id END) AS moved_#{index}",
             ids.map(&:to_s)])
      end
      return groups.map { 0 } if columns.empty?

      row = Array(moves.where(journal_details: { value: groups.flatten.uniq.map(&:to_s) }).pick(*columns.map { |c| Arel.sql(c) }))
      counts = row.map(&:to_i).each
      groups.map { |ids| ids.empty? ? 0 : counts.next }
    end

    # Opened and closed tickets per calendar week (Monday to Sunday, the viewer's zone), the last `weeks`
    # weeks, oldest first. The current week is partial unless today is a Sunday.
    def weekly(weeks: 8)
      monday = @scope.today - (@scope.today.cwday - 1)
      starts = Array.new(weeks) { |index| monday - (7 * (weeks - 1 - index)) }
      edges = (starts + [monday + 7]).map { |date| @scope.day_start(date) }
      columns = starts.each_index.flat_map do |i|
        %w[created_on closed_on].map { |field| week_column(field, edges[i], edges[i + 1]) }
      end
      row = visible.where('issues.created_on >= :from OR issues.closed_on >= :from', from: edges.first)
                   .pick(*columns.map { |c| Arel.sql(c) }).map(&:to_i)
      starts.each_with_index.map do |date, i|
        { start: date.iso8601, opened: row[2 * i], closed: row[(2 * i) + 1], partial: i == weeks - 1 && @scope.today.cwday != 7 }
      end
    end

    # Age in days of the oldest open ticket of a tracker, nil when it has none.
    def oldest_open_days(tracker_id)
      created = visible.open.where(tracker_id: tracker_id).minimum(:created_on)
      ((Time.current - created) / 1.day).floor if created
    end

    private

    def visible
      Issue.visible(@scope.user).where(project_id: @scope.project_ids)
    end

    # Status changes made in the period, one row per change, on visible tickets.
    def moves
      visible.joins(journals: :details)
             .where(journals: { created_on: @scope.from_time...@scope.to_time })
             .where(journal_details: { property: 'attr', prop_key: 'status_id' })
    end

    def week_column(field, from, to)
      sql(["COUNT(CASE WHEN issues.#{field} >= ? AND issues.#{field} < ? THEN 1 END)", from, to])
    end

    def sql(array)
      Issue.sanitize_sql_array(array)
    end
  end
end
