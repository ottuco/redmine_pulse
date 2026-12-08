# frozen_string_literal: true

module Glance
  # What one viewer looks at: the project (the root, or one project inside its tree) and the period.
  # The tree is the root project's, without archived projects and without the Initiatives project.
  class Scope
    class NotFound < StandardError; end

    attr_reader :user, :days, :project, :settings

    # `settings` lets a caller that already parsed them (the controller) share one instance.
    def initialize(user:, project_identifier: nil, days: 7, settings: Settings.current)
      @user = user
      @days = days
      @settings = settings
      @root = Project.find_by(id: @settings.root_project_id) or raise NotFound, 'root project'
      @project = find_project(project_identifier)
    end

    # The viewer's own day (their time zone, else the server's), as Redmine's own filters read it.
    def today
      user.today
    end

    def from
      today - (days - 1)
    end

    # "Last N days" the way Redmine reads it (today and the N - 1 days before), as a date filter's operator and values.
    def period
      ['>t-', [days - 1]]
    end

    # Ids of the statuses that are not closed, worked out once per request.
    def open_status_ids
      shared(:open_status_ids) { IssueStatus.where(is_closed: false).pluck(:id).to_set }
    end

    # Start of the first day of the period, in UTC.
    def from_time
      day_start(from)
    end

    # Start of the day after today, in UTC: the period is from_time up to, not including, this.
    def to_time
      day_start(today + 1)
    end

    # Midnight at the start of `date` in the viewer's zone (else the server's), as a UTC Time.
    def day_start(date)
      zone = user.time_zone
      (zone ? zone.local(date.year, date.month, date.day) : Time.local(date.year, date.month, date.day)).utc
    end

    # Ids of the projects whose tickets count: the project and the active ones below it, except Initiatives.
    def project_ids
      tree.select { |p| p.lft >= project.lft && p.rgt <= project.rgt }.map(&:id)
    end

    # The query parameters every Glance list starts from: the project's issue list, every subproject
    # except Initiatives (all of them when no Initiatives project is set).
    def base_params
      initiatives_id = @settings.initiatives_project_id
      {
        'set_filter' => '1', 'project_id' => project.identifier, 'f' => ['subproject_id'],
        'op' => { 'subproject_id' => initiatives_id ? '!' : '*' },
        'v' => initiatives_id ? { 'subproject_id' => [initiatives_id.to_s] } : {}
      }
    end

    # Runs the block with the viewer as User.current, as Redmine's queries read it.
    def as_viewer
      previous = User.current
      User.current = user
      yield
    ensure
      User.current = previous
    end

    # The one IssueQuery every Filter of this scope runs through. Building a query costs about a dozen queries
    # (its filter lists), so it is built once and each Filter resets its filters.
    def query
      @query ||= IssueQuery.new(name: '_', project: project)
    end

    # False for a viewer who cannot open the project (the default root, when they only belong to a sub-project):
    # its issue list answers 403, and its name stays private.
    def project_visible?
      return @project_visible if defined?(@project_visible)

      @project_visible = project.visible?(user)
    end

    # Something several numbers of one request share, worked out once (the block runs on the first call).
    def shared(name)
      (@shared ||= {}).fetch(name) { @shared[name] = yield }
    end

    # Every Meta field except computed_at and refresh_after (the API adds those).
    def meta
      {
        days: days, today: today.iso8601, cache_minutes: @settings.cache_minutes, team_min_open: @settings.team_min_open,
        project: project_visible? ? project_summary(project) : hidden_project_summary,
        projects: nested_projects,
        viewer: { id: user.id, name: user.name, admin: user.admin? },
        warnings: user.admin? ? @settings.warnings : []
      }
    end

    private

    def find_project(identifier)
      return @root if identifier.blank? || identifier == @root.identifier

      found = tree.find { |p| p.identifier == identifier }
      raise NotFound, identifier unless found&.visible?(user)

      found
    end

    # The root and everything below it, in tree order.
    def tree
      @tree ||= @root.self_and_descendants.where(status: [Project::STATUS_ACTIVE, Project::STATUS_CLOSED])
                     .reorder(:lft).to_a.reject { |p| p.id == @settings.initiatives_project_id }
    end

    def hidden_project_summary
      { id: project.id, name: I18n.t('label_glance_all_projects'), identifier: '' }
    end

    def project_summary(record)
      { id: record.id, name: record.name, identifier: record.identifier }
    end

    # The projects the viewer can open, with their depth below the root.
    def nested_projects
      open_rgts = []
      tree.filter_map do |p|
        open_rgts.pop while open_rgts.any? && open_rgts.last < p.lft
        depth = open_rgts.size
        open_rgts.push(p.rgt)
        { id: p.id, name: p.name, identifier: p.identifier, depth: depth } if p.visible?(user)
      end
    end
  end
end
