# Deep health check for the external uptime monitor (Better Stack).
# Inherits from ActionController::API, not ApplicationController, so it skips
# sign-in, allow_browser (406 for non-browser agents), sessions, cookies and CSRF.
class HealthController < ActionController::API
  def show
    check = HealthCheck.new

    response.headers["Cache-Control"] = "no-store"
    render json: check.as_json, status: check.healthy? ? :ok : :service_unavailable
  end
end
