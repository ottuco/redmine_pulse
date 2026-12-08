# frozen_string_literal: true

require 'digest/sha1'

module Glance
  # The plugin's settings: one JSON string in Setting.plugin_glance['config'] (see the settings page),
  # parsed and checked on read. Nothing here raises: a problem that stops Glance working (not JSON, no root
  # project, no buckets) is an error and makes #ready? false; an id that no longer exists (a deleted status,
  # group, field) is dropped and listed under #warnings.
  class Settings
    DEFAULTS = {
      'root_project_id' => nil,
      'initiatives_project_id' => nil,
      'buckets' => {},
      'pipeline' => [],
      'released_status_id' => nil,
      'finished_status_ids' => [],
      'security_tracker_id' => nil,
      'urgent_priority_ids' => [],
      'roles' => [],
      'initiative_fields' => {},
      'initiative_groups' => [],
      'initiative_active_status_ids' => [],
      'health_values' => { 'healthy' => 'Healthy', 'at_risk' => 'At Risk', 'critical' => 'Critical' },
      'cache_minutes' => 5,
      'team_min_open' => 3
    }.freeze

    BUCKETS = %w[working waiting done new hold].freeze
    # The buckets as symbols, and with :other (an open status that is not mapped) as pages count them.
    BUCKET_NAMES = BUCKETS.map(&:to_sym).freeze
    BUCKETS_WITH_OTHER = (BUCKET_NAMES + [:other]).freeze
    # Role keys the pages use for themselves: the Other row and the all-roles row.
    RESERVED_ROLE_KEYS = %w[other everyone].freeze

    # SHA1 of the settings text as stored: changes whenever the settings do (a cache keyed on it goes stale).
    attr_reader :digest

    attr_reader :errors, :warnings,
                :root_project_id, :initiatives_project_id, :buckets, :pipeline, :released_status_id,
                :finished_status_ids, :security_tracker_id, :urgent_priority_ids, :roles, :initiative_fields,
                :initiative_groups, :initiative_active_status_ids, :health_values, :cache_minutes, :team_min_open

    def self.current
      new(Setting.plugin_glance['config'])
    end

    # The raw text as stored (a String, or an already parsed Hash).
    def initialize(raw)
      @errors = []
      @warnings = []
      @digest = Digest::SHA1.hexdigest(raw.to_s)
      data = DEFAULTS.merge(parse(raw))
      unreadable = @errors.any?
      read_projects(data)
      read_statuses(data)
      read_rest(data)
      read_counts(data)
      check_required unless unreadable
    end

    def ready?
      errors.empty?
    end

    # :working, :waiting, :done, :new, :hold, or :other for an open status that is not mapped.
    def bucket_for(status_id)
      @buckets.fetch(status_id.to_i, :other)
    end

    def statuses_in(bucket)
      @buckets.select { |_id, name| name == bucket.to_sym }.keys
    end

    private

    def parse(raw)
      data = raw.is_a?(String) ? JSON.parse(raw) : raw
      return data if data.is_a?(Hash)

      @errors << t('not_object')
      {}
    rescue JSON::ParserError => e
      @errors << t('not_json', message: e.message.lines.first.to_s.strip[0, 200])
      {}
    end

    def read_projects(data)
      @root_project_id = id(data['root_project_id'], 'root_project_id')
      @missing_root = @root_project_id if @root_project_id && !Project.exists?(@root_project_id)
      @root_project_id = nil if @missing_root
      @initiatives_project_id = existing(Project, [id(data['initiatives_project_id'], 'initiatives_project_id')].compact,
                                         'initiatives_project_id', :project).first
    end

    def check_required
      @errors << (@missing_root ? t('root_missing', id: @missing_root) : t('no_root')) if @root_project_id.nil?
      @errors << t('no_buckets') if @buckets.empty?
    end

    def read_statuses(data)
      @buckets = read_buckets(data['buckets'])
      @pipeline = Array(data['pipeline']).filter_map do |stage|
        next skip('pipeline') unless stage.is_a?(Hash) && stage['label'].present?

        # `new: true` marks a stage that is new to the team (the page tags it "New")
        { label: stage['label'].to_s, status_ids: statuses(stage['status_ids'], 'pipeline'), new: stage['new'] == true }
      end
      @released_status_id = statuses([data['released_status_id']].compact, 'released_status_id').first
      @finished_status_ids = statuses(data['finished_status_ids'], 'finished_status_ids')
      @initiative_groups = statuses(data['initiative_groups'], 'initiative_groups')
      @initiative_active_status_ids = statuses(data['initiative_active_status_ids'], 'initiative_active_status_ids')
    end

    def read_rest(data)
      @security_tracker_id = existing(Tracker, [id(data['security_tracker_id'], 'security_tracker_id')].compact,
                                      'security_tracker_id', :tracker).first
      @urgent_priority_ids = existing(IssuePriority, ids(data['urgent_priority_ids'], 'urgent_priority_ids'),
                                      'urgent_priority_ids', :priority)
      @roles = Array(data['roles']).filter_map.with_index(1) { |role, index| read_role(role, index) }
      @initiative_fields = read_fields(data['initiative_fields'])
      @health_values = DEFAULTS['health_values'].merge(data['health_values'].is_a?(Hash) ? data['health_values'] : {})
    end

    def read_counts(data)
      @cache_minutes = positive(data['cache_minutes'], DEFAULTS['cache_minutes'])
      @team_min_open = positive(data['team_min_open'], DEFAULTS['team_min_open'])
    end

    def read_role(role, index)
      return skip('roles') unless role.is_a?(Hash) && role['key'].present?
      return reserved(role['key']) if RESERVED_ROLE_KEYS.include?(role['key'].to_s)

      groups = existing(Group, ids(role['group_ids'], 'roles'), 'roles', :group)
      { key: role['key'].to_s, label: (role['label'].presence || role['key']).to_s, group_ids: groups,
        position: id(role['position'], 'roles') || index }
    end

    def read_fields(value)
      return {} unless value.is_a?(Hash)

      found = existing(CustomField, value.values.filter_map { |v| id(v, 'initiative_fields') }, 'initiative_fields', :field)
      value.filter_map { |name, v| [name.to_s, id(v, 'initiative_fields')] if found.include?(id(v, 'initiative_fields')) }.to_h
    end

    def read_buckets(value)
      return {} unless value.is_a?(Hash)

      mapped = value.filter_map { |status_id, bucket| bucket_entry(id(status_id, 'buckets'), bucket) }.to_h
      found = existing(IssueStatus, mapped.keys, 'buckets', :status)
      mapped.slice(*found)
    end

    def bucket_entry(status_id, bucket)
      return unless status_id
      return [status_id, bucket.to_s.to_sym] if BUCKETS.include?(bucket.to_s)

      @warnings << t('invalid_bucket', id: status_id, bucket: bucket.inspect)
      nil
    end

    def statuses(list, key)
      existing(IssueStatus, ids(list, key), key, :status)
    end

    def ids(list, key)
      Array(list).filter_map { |value| id(value, key) }
    end

    def id(value, key)
      return value if value.is_a?(Integer)
      return value.to_i if value.is_a?(String) && value.match?(/\A\d+\z/)

      @warnings << t('invalid_id', key: key, value: value.inspect) unless value.nil?
      nil
    end

    def positive(value, default)
      value.is_a?(Integer) && value.positive? ? value : default
    end

    # Keeps the ids whose record exists; names each missing one in the warnings.
    def existing(model, wanted, key, kind)
      found = model.where(id: wanted).pluck(:id)
      (wanted - found).each { |missing| @warnings << t('missing', key: key, kind: t("kind.#{kind}"), id: missing) }
      wanted & found
    end

    def reserved(key)
      @warnings << t('reserved_role', key: key)
      nil
    end

    def skip(key)
      @warnings << t('invalid_entry', key: key)
      nil
    end

    def t(key, **options)
      I18n.t("glance.settings.#{key}", **options)
    end
  end
end
