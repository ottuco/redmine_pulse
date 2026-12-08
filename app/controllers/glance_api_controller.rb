# frozen_string_literal: true

# The JSON behind the page: per-viewer numbers only, never ticket rows.
class GlanceApiController < ApplicationController
  # Redmine's own login check redirects; the API answers JSON instead.
  skip_before_action :check_if_login_required
  before_action :require_viewer, :require_ready

  rescue_from Glance::Scope::NotFound do
    render json: { error: 'not_found' }, status: :not_found
  end

  def overview
    render_payload Glance::Overview
  end

  def initiatives
    render_payload Glance::Initiatives
  end

  def team
    render_payload Glance::Team
  end

  private

  # The page's payload for this viewer, period and project: from the cache, or computed (see Glance::Cache).
  def render_payload(page)
    payload = Glance::Cache.fetch(user: User.current, page: action_name, force: params[:refresh] == '1', settings: settings,
                                 params: { days: days, project: params[:project] }) do
      scope = Glance::Scope.new(user: User.current, project_identifier: params[:project], days: days, settings: settings)
      page.new(scope).to_h
    end
    render json: payload
  end

  def require_viewer
    render json: { error: 'unauthorized' }, status: :unauthorized unless User.current.logged?
  end

  # Parsed once per request, then handed to the scope.
  def settings
    @settings ||= Glance::Settings.current
  end

  def require_ready
    render json: { error: 'not_configured' }, status: :service_unavailable unless settings.ready?
  end

  def days
    params[:days].to_s == '30' ? 30 : 7
  end
end
