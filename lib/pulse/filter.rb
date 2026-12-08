# frozen_string_literal: true

module Pulse
  # One issue-list filter, giving both its link and its count from Redmine's own IssueQuery, built from
  # the very same parameters, so a number and the list behind it cannot disagree.
  #
  #   Pulse::Filter.new(scope, 'status_id' => ['=', [3]], 'closed_on' => ['>t-', [6]])
  #
  # `filters` maps a filter name to [operator] or [operator, [values]].
  class Filter
    GROUPS = %w[status tracker assigned_to].freeze

    def initialize(scope, filters = {})
      @scope = scope
      @filters = filters
    end

    # The issue list of the scope's project, opened with these filters; nil when the viewer cannot open
    # that project (the link would be a 403).
    def url
      return unless @scope.project_visible?

      "#{Redmine::Utils.relative_url_root}/projects/#{@scope.project.identifier}/issues?#{query_string}"
    end

    def count
      with_query { |query| query.issue_count }
    end

    # Counts per `group` ('status', 'tracker' or 'assigned_to'): { id => count }, with nil for unassigned.
    def count_by(group)
      raise ArgumentError, "cannot group by #{group}" unless GROUPS.include?(group)

      with_query do |query|
        query.group_by = group
        query.result_count_by_group.transform_keys { |key| key.respond_to?(:id) ? key.id : key }
      end
    end

    def num
      { n: count, url: url, exact: true }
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

    # The query a browser following #url would build, evaluated for the scope's viewer.
    def with_query
      parsed = Rack::Utils.parse_nested_query(query_string).with_indifferent_access
      @scope.as_viewer do
        yield IssueQuery.new(name: '_', project: @scope.project).build_from_params(parsed)
      end
    end
  end
end
