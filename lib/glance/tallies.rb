# frozen_string_literal: true

module Glance
  # Tickets per assignee and status, all of them and the ones untouched for STALE_DAYS or more: two grouped
  # queries that the Overview (per status) and the Team (per person, and so per role) both read, run once per
  # scope.
  class Tallies
    STALE_DAYS = 30

    def self.for(scope)
      scope.shared(:tallies) { new(scope) }
    end

    def initialize(scope)
      @scope = scope
    end

    # { [user_id, status_id] => count }, every status, with nil for unassigned tickets.
    def all
      @all ||= Filter.new(@scope, 'status_id' => ['*']).count_by('assigned_to', 'status')
    end

    # The same for tickets whose last update is STALE_DAYS or more days old.
    def stale
      @stale ||= Filter.new(@scope, 'status_id' => ['*'], 'updated_on' => ['<t-', [STALE_DAYS]]).count_by('assigned_to', 'status')
    end

    # Counts summed over the assignees: { status_id => count }.
    def by_status(counts)
      counts.each_with_object(Hash.new(0)) { |((_user_id, status_id), n), result| result[status_id] += n }
    end
  end
end
