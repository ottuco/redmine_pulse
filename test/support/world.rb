# frozen_string_literal: true

# A small fictional company in Redmine, for the tests: a root project with two sub-projects and an
# Initiatives project, one user per group, and a complete Glance configuration.
#
#   world = GlanceWorld.build
#   world.configure!
#   world.ticket(project: world.api, status: world.in_progress, assigned_to: world.dev)
class GlanceWorld < Struct.new(
  :eng, :api, :web, :initiatives, :other_root,
  :new, :in_progress, :in_review, :in_qa, :in_uat, :reopened, :feedback, :blocked, :on_hold,
  :done, :released, :closed, :rejected,
  :task, :bug, :security, :initiative,
  :devs, :qa, :ops, :csd, :pms, :leads,
  :dev, :tester, :devops, :support, :pm, :lead, :outsider, :own_only,
  :member_role, :own_role, :fields, :urgent, :normal,
  keyword_init: true
)
  PASSWORD = 'glance-pass-1'

  def self.build
    Builder.new.build
  end

  # The settings of a complete install; `overrides` replace whole keys.
  def config(overrides = {})
    {
      'root_project_id' => eng.id,
      'initiatives_project_id' => initiatives.id,
      'buckets' => {
        new.id => 'new', in_progress.id => 'working', in_review.id => 'working', in_qa.id => 'working',
        in_uat.id => 'working', reopened.id => 'working', feedback.id => 'waiting', blocked.id => 'waiting',
        on_hold.id => 'hold', done.id => 'done'
      }.transform_keys(&:to_s),
      'pipeline' => [
        { 'label' => 'New', 'status_ids' => [new.id] },
        { 'label' => 'In progress', 'status_ids' => [in_progress.id, reopened.id] },
        { 'label' => 'In review', 'status_ids' => [in_review.id] },
        { 'label' => 'In QA', 'status_ids' => [in_qa.id] },
        { 'label' => 'In UAT', 'status_ids' => [in_uat.id], 'new' => true },
        { 'label' => 'Done', 'status_ids' => [done.id] }
      ],
      'released_status_id' => released.id,
      'finished_status_ids' => [done.id, released.id, closed.id],
      'security_tracker_id' => security.id,
      'urgent_priority_ids' => [urgent.id],
      'roles' => [
        { 'key' => 'leads', 'label' => 'Leads', 'group_ids' => [leads.id], 'position' => 1 },
        { 'key' => 'ops', 'label' => 'DevOps', 'group_ids' => [ops.id], 'position' => 2 },
        { 'key' => 'qa', 'label' => 'QA', 'group_ids' => [qa.id], 'position' => 3 },
        { 'key' => 'csd', 'label' => 'Support', 'group_ids' => [csd.id], 'position' => 4 },
        { 'key' => 'pms', 'label' => 'PMs', 'group_ids' => [pms.id], 'position' => 5 },
        { 'key' => 'devs', 'label' => 'Developers', 'group_ids' => [devs.id], 'position' => 6 }
      ],
      'initiative_fields' => fields.transform_keys(&:to_s).transform_values(&:id),
      'initiative_groups' => [],
      'initiative_active_status_ids' => [],
      'health_values' => { 'healthy' => 'Healthy', 'at_risk' => 'At Risk', 'critical' => 'Critical' },
      'cache_minutes' => 5,
      'team_min_open' => 3
    }.merge(overrides)
  end

  # Writes the settings as the settings page does: one JSON string.
  def configure!(overrides = {})
    Setting.plugin_glance = { 'config' => JSON.pretty_generate(config(overrides)) }
    Setting.clear_cache
  end

  # Creates a ticket. Dates can be set (created_on, updated_on, closed_on); Redmine would stamp them. `parent`
  # makes it a sub-ticket (in any project: the world sets cross-project sub-tickets for it); `values` sets custom
  # fields, { custom field => value }.
  def ticket(project: eng, status: new, tracker: task, assigned_to: nil, priority: normal, subject: nil, parent: nil,
             values: {}, **dates)
    Setting.cross_project_subtasks = 'system' if parent
    issue = Issue.new(project: project, tracker: tracker, status: status, author: lead, priority: priority,
                      assigned_to: assigned_to, subject: subject || "Ticket #{Issue.count + 1}")
    issue.parent_issue_id = parent.id if parent
    issue.custom_field_values = values.to_h { |field, value| [field.id.to_s, value] } if values.any?
    issue.save!
    dates = dates.slice(:created_on, :updated_on, :closed_on)
    Issue.where(id: issue.id).update_all(dates) if dates.any?
    issue.reload
  end

  # Builds the records; nothing here is part of the plugin.
  class Builder
    def build
      statuses = status_records
      trackers = tracker_records(statuses[:new])
      priorities = IssuePriority.where(type: 'IssuePriority').to_a
      projects = project_records(trackers.values)
      groups = %i[devs qa ops csd pms leads].to_h { |key| [key, Group.create!(lastname: "Glance #{key}")] }
      users = user_records(groups)
      roles = role_records
      members(projects, groups, users, roles)

      GlanceWorld.new(
        **projects, **statuses, **trackers, **groups, **users,
        member_role: roles[:member], own_role: roles[:own], fields: field_records(trackers[:initiative]),
        urgent: priorities.max_by(&:position), normal: priorities.find(&:is_default) || priorities.first
      )
    end

    private

    def status_records
      {
        new: ['To do', false], in_progress: ['In progress', false], in_review: ['In review', false],
        in_qa: ['In QA', false], in_uat: ['In UAT', false], reopened: ['Reopened', false],
        feedback: ['Waiting feedback', false], blocked: ['Blocked', false], on_hold: ['On hold', false],
        done: ['Done', false], released: ['Released', true], closed: ['Closed out', true], rejected: ['Declined', true]
      }.transform_values { |name, closed| IssueStatus.create!(name: name, is_closed: closed) }
    end

    def tracker_records(default_status)
      { task: 'Task', bug: 'Defect', security: 'Security task', initiative: 'Initiative' }.transform_values do |name|
        Tracker.create!(name: name, default_status: default_status)
      end
    end

    def project_records(trackers)
      eng = create_project('Engineering', 'eng', trackers)
      children = { api: 'API', web: 'Web', initiatives: 'Initiatives' }.to_h do |key, name|
        [key, create_project(name, key.to_s, trackers, parent: eng, inherit_members: true)]
      end
      { eng: eng, **children, other_root: create_project('Elsewhere', 'elsewhere', trackers) }
    end

    def create_project(name, identifier, trackers, **attrs)
      Project.create!(name: name, identifier: identifier, is_public: false, tracker_ids: trackers.map(&:id),
                      enabled_module_names: %w[issue_tracking], **attrs)
    end

    def user_records(groups)
      names = { dev: :devs, tester: :qa, devops: :ops, support: :csd, pm: :pms, lead: :leads }
      users = names.to_h do |login, group|
        user = create_user(login)
        groups[group].users << user
        [login, user]
      end
      users.merge(outsider: create_user(:outsider), own_only: create_user(:own_only))
    end

    def create_user(login)
      User.create!(login: login.to_s, firstname: login.to_s.capitalize, lastname: 'Glance', mail: "#{login}@example.test",
                   password: PASSWORD, password_confirmation: PASSWORD, language: 'en')
    end

    def role_records
      {
        member: Role.create!(name: 'Glance member', permissions: %i[view_issues], issues_visibility: 'all'),
        own: Role.create!(name: 'Glance own tickets', permissions: %i[view_issues], issues_visibility: 'own')
      }
    end

    # Groups hold the access of their users; pms and leads hold none (label only), so those two
    # users are members themselves.
    def members(projects, groups, users, roles)
      eng = projects[:eng].reload # its tree position changed when the sub-projects were added
      %i[devs qa ops csd].each { |key| Member.create!(project: eng, principal: groups[key], roles: [roles[:member]]) }
      %i[pm lead].each { |key| Member.create!(project: eng, principal: users[key], roles: [roles[:member]]) }
      Member.create!(project: eng, principal: users[:own_only], roles: [roles[:own]])
    end

    def field_records(initiative)
      lists = {
        stage: %w[Discovery Build Rollout], next_stage: %w[Discovery Build Rollout],
        health: ['Healthy', 'At Risk', 'Critical'], impact: %w[Low Medium High]
      }
      fields = lists.to_h do |key, values|
        [key, IssueCustomField.create!(name: "Glance #{key}", field_format: 'list', possible_values: values,
                                       is_for_all: true, tracker_ids: [initiative.id])]
      end
      fields[:target] = IssueCustomField.create!(name: 'Glance target', field_format: 'date', is_for_all: true,
                                                 tracker_ids: [initiative.id])
      fields[:owner] = IssueCustomField.create!(name: 'Glance owner', field_format: 'user', is_for_all: true,
                                                tracker_ids: [initiative.id])
      fields
    end
  end
end
