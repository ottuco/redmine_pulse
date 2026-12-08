# frozen_string_literal: true

module Pulse
  # Who is what: a person's role comes from the Orbit groups mapped in the settings, first match wins
  # (the order of the settings' `roles` array); anyone else is 'other'. Redmine's own roles are not used.
  class Roles
    OTHER = 'other'

    def initialize(settings)
      @settings = settings
    end

    # The key of the first role (in the settings' order) with a group the user belongs to, else 'other'.
    def role_of(user_id)
      members.fetch(user_id.to_i, [OTHER]).first
    end

    # The role's name: the settings' label; 'other' comes from the locale.
    def label(key)
      return I18n.t('pulse.roles.other') if key == OTHER

      @settings.roles.find { |role| role[:key] == key }&.fetch(:label) || key
    end

    # The users of a mapped role (those in its groups, the first role winning); with `active: true` only the
    # active ones. `among` narrows to those ids. For 'other' (no group to list): those of `among` that are in
    # no mapped group, and nothing without `among`.
    def user_ids(key, among: nil, active: false)
      ids = if key == OTHER
              Array(among).reject { |id| members.key?(id) }
            else
              found = members.select { |_id, (role, is_active)| role == key && (is_active || !active) }.keys
              among ? found & among : found
            end
      ids.sort
    end

    # Role keys in the order they are shown: by `position` (ties keep the settings' order), 'other' last.
    def display_order
      keys = @settings.roles.each_with_index.sort_by { |role, index| [role[:position], index] }.map { |role, _| role[:key] }
      keys.uniq + [OTHER]
    end

    private

    # { user id => [role key, active] } for everyone in a mapped group, the first role winning.
    def members
      @members ||= begin
        groups = Group.where(id: @settings.roles.flat_map { |role| role[:group_ids] }.uniq).preload(:users).index_by(&:id)
        @settings.roles.each_with_object({}) do |role, result|
          role[:group_ids].each do |group_id|
            groups[group_id]&.users&.each { |user| result[user.id] ||= [role[:key], user.active?] }
          end
        end
      end
    end
  end
end
