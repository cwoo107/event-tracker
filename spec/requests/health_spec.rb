require "rails_helper"

RSpec.describe "Health", type: :request do
  let(:monitor_agent) { { "User-Agent" => "Better Stack Better Uptime Bot" } }

  def stub_health_check(healthy:, checks:)
    as_json = { "status" => healthy ? "ok" : "fail", "checks" => checks }
    allow(HealthCheck).to receive(:new).and_return(instance_double(HealthCheck, healthy?: healthy, as_json:))
  end

  context "when every check passes" do
    before { stub_health_check(healthy: true, checks: { "database" => "ok", "cache" => "ok", "jobs" => "ok" }) }

    it "returns 200 with the check results as JSON" do
      get health_path, headers: monitor_agent

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body).to eq(
        "status" => "ok", "checks" => { "database" => "ok", "cache" => "ok", "jobs" => "ok" }
      )
    end

    it "is never cached" do
      get health_path

      expect(response.headers["Cache-Control"]).to include("no-store")
    end

    it "answers JSON even when HTML is requested" do
      get health_path, headers: { "Accept" => "text/html" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
    end

    it "answers HEAD requests" do
      head health_path, headers: monitor_agent

      expect(response).to have_http_status(:ok)
    end

    it "works for a signed-out, non-browser client without starting a session" do
      expect { get health_path, headers: monitor_agent }.not_to change(Session, :count)

      expect(response).to have_http_status(:ok)
      expect(response.headers["Set-Cookie"]).to be_blank
    end
  end

  context "when a check fails" do
    before { stub_health_check(healthy: false, checks: { "database" => "ok", "cache" => "ok", "jobs" => "fail" }) }

    it "returns 503 and names the failing check" do
      get health_path, headers: monitor_agent

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).to include("status" => "fail")
      expect(response.parsed_body["checks"]).to include("jobs" => "fail")
      expect(response.headers["Cache-Control"]).to include("no-store")
    end
  end
end
