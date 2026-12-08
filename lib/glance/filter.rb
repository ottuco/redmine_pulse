# frozen_string_literal: true

module Glance
  # One issue-list filter, giving both its link and its count from Redmine's own IssueQuery, built from
  # the very same parameters, so a number and the list behind it cannot disagree.
  #
  #   Glance::Filter.new(scope, 'status_id' => ['=', [3]], 'closed_on' => ['>t-', [6]])
  #
  # `filters` maps a filter name to [operator] or [operator, [values]].
  class Filter
    GROUPS = { 'status' => 'issues.status_id', 'tracker' => 'issues.tracker_id',
               'assigned_to' => 'issues.assigned_to_id' }.freeze

    def initialize(scope, filters = {})
      @scope = scope
      @filters = filters
    end

    # The issue list of the scope's project, opened with these filters; nil when the viewer cannot open
    # that project (the link would be a 403) or when a filter matches nothing (see #empty?).
    def url
      return if empty? || !@scope.project_visible?

      "#{Redmine::Utils.relative_url_root}/projects/#{@scope.project.identifier}/issues?#{query_string}"
    end

    # True when a filter lists the values to match (`=`) and the list is empty, for example the statuses of a
    # bucket this install does not use. It matches nothing, so no query runs (an empty list would make an
    # invalid one) and there is no list to link to.
    def empty?
      @filters.any? { |_field, (operator, values)| operator == '=' && Array(values).empty? }
    end

    def count
      return 0 if empty?

      with_query { |query| query.issue_count }
    end

    # Counts per `group` ('status', 'tracker' or 'assigned_to'): { id => count }, with nil for unassigned.
    # With several groups the keys are arrays: count_by('assigned_to', 'status') => { [user_id, status_id] => count }.
    # The query's own scope grouped on the id columns (Query#result_count_by_group would load every record).
    def count_by(*groups)
      raise ArgumentError, 'nothing to group by' if groups.empty?

      columns = groups.map { |group| GROUPS.fetch(group) { raise ArgumentError, "cannot group by #{group}" } }
      return {} if empty?

      with_query { |query| query.base_scope.group(*columns).count }
    end

    # The number and its link. Pass `known` when the count came from a grouped query already; `exact: false`
    # marks a number that only approximates its list (the link opens the nearest list).
    def num(known = nil, exact: true)
      { n: empty? ? 0 : (known || count), url: url, exact: exact }
    end

    private

    def params
      base = @scope.base_params.except('project_id')
      f = base['f'].dup
      op = base['op'].dup
      v = base['v'].dup
      @filters.each do |field, (operator, values)|
        f << field
        op[field] = operator
        v[field] = Array(values).map(&:to_s) if values.present?
      end
      base.merge('f' => f, 'op' => op, 'v' => v).reject { |_key, value| value.blank? }
    end

    # Readable brackets in the link; Rails reads both forms.
    def query_string
      params.to_query.gsub('%5B', '[').gsub('%5D', ']')
    end

    # The query a browser following #url would build (on the scope's shared query), evaluated for the scope's viewer.
    def with_query
      parsed = Rack::Utils.parse_nested_query(query_string).with_indifferent_access
      @scope.as_viewer { yield @scope.query.build_from_params(parsed) }
    end
  end
end
