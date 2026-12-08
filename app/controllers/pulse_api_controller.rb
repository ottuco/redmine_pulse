# frozen_string_literal: true

# The JSON behind the page: per-viewer numbers only, never ticket rows.
class PulseApiController < ApplicationController
  # Redmine's own login check redirects; the API answers JSON instead.
  skip_before_action :check_if_login_required
  before_action :require_viewer, :require_ready

  rescue_from Pulse::Scope::NotFound do
    render json: { error: 'not_found' }, status: :not_found
  end

  def overview
    render_payload Pulse::Overview
  end

  def initiatives
    render_payload Pulse::Initiatives
  end

  def team
    render_payload Pulse::Team
  end

  private

  # The page's payload for this viewer, period and project, with the time it was computed.
  def render_payload(page)
    scope = Pulse::Scope.new(user: User.current, project_identifier: params[:project], days: days, settings: settings)
    payload = page.new(scope).to_h
    payload[:meta] = payload[:meta].merge(computed_at: Time.now.utc.iso8601, refresh_after: nil)
    render json: payload
  end

  def require_viewer
    render json: { error: 'unauthorized' }, status: :unauthorized unless User.current.logged?
  end

  # Parsed once per request, then handed to the scope.
  def settings
    @settings ||= Pulse::Settings.current
  end

  def require_ready
    render json: { error: 'not_configured' }, status: :service_unavailable unless settings.ready?
  end

  def days
    params[:days].to_s == '30' ? 30 : 7
  end
end
