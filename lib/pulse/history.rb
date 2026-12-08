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

    # Tickets that reached Done, Released or Closed in the period (not Rejected), credited to whoever was the
    # assignee when they first did: { user id => count }. A ticket counts once, at its first such move in the
    # period (journals are ordered by time, then id: timestamps may be whole seconds). The assignee at that
    # move is the latest assignee change at or before it (the same journal included, a later journal of the
    # same second not); with none before it, the old value of the first change after it; with no change at
    # all, the current assignee. Unassigned tickets credit nobody.
    def finished
      moved = first_finished_moves
      return {} if moved.empty?

      changes = assignee_changes(moved.keys)
      moved.each_with_object(Hash.new(0)) do |(issue_id, (at, journal_id, current)), credits|
        user_id = assignee_at(changes[issue_id], [at, journal_id], current)
        credits[user_id] += 1 if user_id
      end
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

    # History entries (journals) in the period on each ticket and all its descendants, in any project, the ones
    # the viewer can see: { ticket id => count }. A ticket nobody touched has no entry. One query.
    def updates_for(issue_ids)
      return {} if issue_ids.empty?

      family_journals(issue_ids).where(journals: { created_on: @scope.from_time...@scope.to_time })
                                .group('initiatives.id').count
    end

    # The time of the latest history entry on each ticket and its descendants, whatever the period:
    # { ticket id => Time }. One query.
    def last_activity_for(issue_ids)
      return {} if issue_ids.empty?

      family_journals(issue_ids).group('initiatives.id').maximum('journals.created_on')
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

    # Journals the viewer can see on the tickets and their descendants (nested set, any project), each row
    # tagged with the ancestor it belongs to as `initiatives.id` (a ticket is its own descendant here).
    def family_journals(issue_ids)
      Journal.visible(@scope.user).where(journalized_type: 'Issue')
             .joins('INNER JOIN issues initiatives ON initiatives.root_id = issues.root_id ' \
                    'AND initiatives.lft <= issues.lft AND initiatives.rgt >= issues.rgt')
             .where('initiatives.id' => issue_ids)
    end

    # Status changes made in the period, one row per change, on visible tickets.
    def moves
      visible.joins(journals: :details)
             .where(journals: { created_on: @scope.from_time...@scope.to_time })
             .where(journal_details: { property: 'attr', prop_key: 'status_id' })
    end

    # { issue id => [time and id of its first finished move in the period, its current assignee id] }
    def first_finished_moves
      ids = @scope.settings.finished_status_ids.map(&:to_s)
      return {} if ids.empty?

      rows = moves.where(journal_details: { value: ids })
                  .pluck('issues.id', 'journals.created_on', 'journals.id', 'issues.assigned_to_id')
      rows.each_with_object({}) do |(id, at, journal_id, assigned), earliest|
        earliest[id] = [at, journal_id, assigned] if earliest[id].nil? || ([at, journal_id] <=> earliest[id].first(2)).negative?
      end
    end

    # { issue id => [[time, journal id, old assignee id, new assignee id], ...] } oldest first. The ids are
    # those of tickets finished in the period, a bounded set, read in slices.
    def assignee_changes(issue_ids)
      issue_ids.each_slice(500).flat_map do |slice|
        JournalDetail.joins(:journal)
                     .where(journals: { journalized_type: 'Issue', journalized_id: slice })
                     .where(property: 'attr', prop_key: 'assigned_to_id')
                     .pluck('journals.journalized_id', 'journals.created_on', 'journals.id', :old_value, :value)
      end.group_by(&:first).transform_values do |list|
        list.sort_by { |(_id, at, journal_id)| [at, journal_id] }
            .map { |(_id, at, journal_id, old, value)| [at, journal_id, old.presence&.to_i, value.presence&.to_i] }
      end
    end

    def assignee_at(changes, finished_at, current)
      return current if changes.blank?

      before = changes.select { |(time, journal_id, *)| ([time, journal_id] <=> finished_at) <= 0 }.last
      before ? before[3] : changes.first[2]
    end

    def week_column(field, from, to)
      sql(["COUNT(CASE WHEN issues.#{field} >= ? AND issues.#{field} < ? THEN 1 END)", from, to])
    end

    def sql(array)
      Issue.sanitize_sql_array(array)
    end
  end
end
