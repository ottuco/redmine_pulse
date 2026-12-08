# frozen_string_literal: true

module Glance
  # The Initiatives page's data for one viewer, in the shape of the API's Initiatives type: the tickets of the
  # Initiatives project the viewer can open, grouped by status, each with its fields (custom fields named in the
  # settings), its sub-tickets by bucket across every project, and the updates in the period.
  #
  # Initiatives are cross-project, so neither the scope's project nor the Overview's exclusion of the
  # Initiatives project applies: initiatives come from that project, their sub-tickets (all descendants, any
  # depth, any project) from the nested set, and both are limited to what the viewer can open (Issue.visible:
  # a child in a private or archived project is neither counted nor named). The period only affects `updates`;
  # `last_activity` is the latest update overall.
  #
  # A fixed number of queries however many initiatives there are: the initiatives, their custom values, their
  # descendants grouped by initiative, status and project, and the journals (see History).
  class Initiatives
    BUCKETS = Settings::BUCKETS_WITH_OTHER
    HEALTH = %w[healthy at_risk critical].freeze
    FIELDS = %w[stage next_stage health target impact owner].freeze

    def initialize(scope)
      @scope = scope
      @settings = scope.settings
    end

    def to_h
      return { meta: @scope.meta, visible: false, groups: [], impacts: [], facts: facts([]) } unless open?

      list = items
      { meta: @scope.meta, visible: true, groups: groups(list), impacts: list.filter_map { |i| i[:impact] }.uniq.sort,
        facts: facts(list) }
    end

    # The active initiatives (status in `initiative_active_status_ids`) by timing, for the Overview gauge:
    # { active:, on_time:, late:, no_target: }. Nil when the viewer cannot open the Initiatives project.
    def timing_counts
      return unless open?

      counts = timings.values.tally
      { active: timings.size, on_time: counts.fetch(:on_time, 0), late: counts.fetch(:late, 0),
        no_target: counts.fetch(:no_target, 0) }
    end

    private

    # Can the viewer open the Initiatives project?
    def open?
      return @open if defined?(@open)

      @project = Project.find_by(id: @settings.initiatives_project_id) if @settings.initiatives_project_id
      @open = !@project.nil? && @project.visible?(@scope.user)
    end

    def active?(status_id)
      @settings.initiative_active_status_ids.include?(status_id)
    end

    # The one on-time rule, for the gauge and the facts alike: an active initiative is :on_time when its target
    # date is today or later, :late when it is before today, :no_target when it has none. nil when not active.
    def timing(status_id, target)
      return unless active?(status_id)
      return :no_target unless target

      target < @scope.today ? :late : :on_time
    end

    # { initiative id => timing } for the active initiatives the viewer can open.
    def timings
      @timings ||= open? ? rows.each_with_object({}) do |row, found|
        timing = timing(row[:status_id], date(field_values['target'][row[:id]]))
        found[row[:id]] = timing if timing
      end : {}
    end

    # { field name => { initiative id => value } } of every initiative, in one query.
    def field_values
      @field_values ||= values(FIELDS, rows.map { |row| row[:id] })
    end

    # [{ id:, subject:, status_id: }] the initiatives the viewer can open, oldest first.
    def rows
      @rows ||= Issue.visible(@scope.user).where(project_id: @settings.initiatives_project_id).reorder(:id)
                     .pluck(:id, :subject, :status_id).map { |id, subject, status_id| { id: id, subject: subject, status_id: status_id } }
    end

    def items
      ids = rows.map { |row| row[:id] }
      history = History.new(@scope)
      updates = history.updates_for(ids)
      last = history.last_activity_for(ids)
      subs = descendants(ids)
      values = field_values
      people = owners(values['owner'])

      rows.map do |row|
        id = row[:id]
        item(row, values.transform_values { |by_issue| by_issue[id] }, people, subs[id],
             updates: updates.fetch(id, 0), last: last[id])
      end
    end

    def item(row, fields, people, subs, updates:, last:)
      target = date(fields['target'])
      status_id = row[:status_id]
      {
        id: row[:id], subject: row[:subject], url: "#{Redmine::Utils.relative_url_root}/issues/#{row[:id]}",
        status: { id: status_id, name: statuses[status_id]&.first.to_s },
        owner: user_owner? ? people[fields['owner']] : fields['owner'].presence,
        impact: fields['impact'].presence, stage: fields['stage'].presence, next_stage: fields['next_stage'].presence,
        health: health(fields['health']), target: target&.iso8601,
        late_days: (target && !statuses.dig(status_id, 1) ? (@scope.today - target).to_i : nil),
        subs: { total: subs[:total], counts: subs[:counts] }, updates: updates, last_activity: last&.utc&.iso8601,
        projects: subs[:projects]
      }
    end

    def groups(list)
      listed = @settings.initiative_groups
      ordered = listed + (list.map { |i| i[:status][:id] }.uniq - listed).sort_by { |id| position(id) }
      by_status = list.group_by { |i| i[:status][:id] }
      ordered.map do |status_id|
        sorted = by_status.fetch(status_id, []).sort_by { |i| [-i[:updates], i[:subject].to_s] }
        { status: { id: status_id, name: statuses[status_id]&.first.to_s }, items: sorted }
      end
    end

    def facts(list)
      late = list.select { |i| timings[i[:id]] == :late }
      { active: timings.size, late_active: late.size,
        late_healthy: late.count { |i| i[:health] == 'healthy' }, with_subs: list.count { |i| i[:subs][:total].positive? },
        total: list.size }
    end

    # { status id => [name, closed?] }
    def statuses
      @statuses ||= IssueStatus.sorted.pluck(:id, :name, :is_closed).to_h { |id, name, closed| [id, [name, closed]] }
    end

    def position(status_id)
      statuses.keys.index(status_id) || statuses.size
    end

    # { initiative id => { total:, counts:, projects: } } over the descendants the viewer can open, from one
    # grouped query (initiative, status, project) and one for the project names.
    def descendants(ids)
      return {} if ids.empty?

      grouped = Issue.visible(@scope.user).joins(Family.join).where('initiatives.id' => ids)
                     .group('initiatives.id', 'issues.status_id', 'issues.project_id').count
      names = Project.where(id: grouped.keys.map(&:last).uniq).pluck(:id, :name).to_h
      grouped.group_by { |(id, _status, _project), _n| id }.transform_values do |entries|
        counts = BUCKETS.to_h { |bucket| [bucket, 0] }.merge(closed: 0)
        entries.each { |(_id, status_id, _project), n| counts[bucket(status_id)] += n }
        { total: entries.sum { |_key, n| n }, counts: counts,
          projects: entries.map { |(_id, _status, project_id), _n| names[project_id] }.compact.uniq.sort }
      end.tap { |found| ids.each { |id| found[id] ||= empty_subs } }
    end

    def empty_subs
      { total: 0, counts: BUCKETS.to_h { |bucket| [bucket, 0] }.merge(closed: 0), projects: [] }
    end

    # :closed for any closed status, else the status's bucket.
    def bucket(status_id)
      statuses.dig(status_id, 1) ? :closed : @settings.bucket_for(status_id)
    end

    # { field name => { initiative id => value } } of the custom fields named in the settings that the viewer
    # may see, in one query.
    def values(names, ids)
      wanted = names.to_h { |name| [name, @settings.initiative_fields[name]] }.select { |_name, field_id| visible_fields.key?(field_id) }
      found = wanted.empty? || ids.empty? ? [] : CustomValue.where(customized_type: 'Issue', customized_id: ids, custom_field_id: wanted.values)
                                                            .pluck(:custom_field_id, :customized_id, :value)
      names.to_h do |name|
        field_id = wanted[name]
        [name, found.select { |field, _id, _value| field == field_id }.to_h { |_field, id, value| [id, value] }]
      end
    end

    # { custom field id => format } of the initiative fields the viewer may see in the Initiatives project (where
    # every initiative lives), as Redmine decides it for the issue page: IssueCustomField#visible_by?.
    def visible_fields
      @visible_fields ||= IssueCustomField.where(id: @settings.initiative_fields.values).includes(:roles)
                                          .select { |field| field.visible_by?(@project, @scope.user) }
                                          .to_h { |field| [field.id, field.field_format] }
    end

    def user_owner?
      visible_fields[@settings.initiative_fields['owner']] == 'user'
    end

    # { user id string => name } for the owner field when it holds users.
    def owners(by_issue)
      return {} unless user_owner?

      Principal.where(id: by_issue.values.compact_blank).to_a.to_h { |user| [user.id.to_s, user.name] }
    end

    def date(value)
      Date.iso8601(value.to_s) if value.present?
    rescue Date::Error
      nil
    end

    # The key of the settings' health names that the value matches (case and spaces aside); nil when none.
    def health(value)
      return if value.blank?

      @settings.health_values.find { |key, name| HEALTH.include?(key) && name.to_s.strip.casecmp?(value.to_s.strip) }&.first
    end
  end
end
