require "rails_helper"

RSpec.describe GoogleCalendar::Authorization do
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:http) { Faraday.new { |builder| builder.adapter :test, stubs } }
  let(:authorization) { described_class.new(redirect_uri: "https://app.example.com/google_calendar/callback", connection: http) }

  before do
    allow(AppCredentials).to receive_messages(google_client_id: "client-123", google_client_secret: "shh")
  end

  def token_response(body, status: 200)
    [ status, { "Content-Type" => "application/json" }, body.to_json ]
  end

  describe "#authorization_url" do
    it "asks for offline calendar access with the given state" do
      uri = Addressable::URI.parse(authorization.authorization_url(state: "abc123"))

      expect(uri.host).to eq("accounts.google.com")
      expect(uri.query_values).to include(
        "client_id" => "client-123", "redirect_uri" => "https://app.example.com/google_calendar/callback",
        "scope" => "https://www.googleapis.com/auth/calendar", "state" => "abc123",
        "access_type" => "offline", "prompt" => "consent", "response_type" => "code"
      )
    end
  end

  describe "#exchange_code" do
    it "returns the granted tokens" do
      stubs.post("https://oauth2.googleapis.com/token") do |env|
        expect(env.body).to include("code=the-code")
        token_response({ access_token: "access-1", refresh_token: "refresh-1", expires_in: 3600 })
      end

      tokens = authorization.exchange_code("the-code")

      expect(tokens.access_token).to eq("access-1")
      expect(tokens.refresh_token).to eq("refresh-1")
      expect(tokens.expires_at).to be_within(5.seconds).of(1.hour.from_now)
    end

    it "raises AuthorizationRevoked when Google rejects the code" do
      stubs.post("https://oauth2.googleapis.com/token") { token_response({ error: "invalid_grant" }, status: 400) }

      expect { authorization.exchange_code("bad") }.to raise_error(GoogleCalendar::AuthorizationRevoked)
    end
  end

  describe "#refresh" do
    it "keeps the existing refresh token when Google doesn't rotate it" do
      stubs.post("https://oauth2.googleapis.com/token") { token_response({ access_token: "access-2", expires_in: 3600 }) }

      tokens = authorization.refresh("refresh-1")

      expect(tokens.access_token).to eq("access-2")
      expect(tokens.refresh_token).to eq("refresh-1")
    end

    it "raises AuthorizationRevoked for a revoked refresh token" do
      stubs.post("https://oauth2.googleapis.com/token") { token_response({ error: "invalid_grant" }, status: 400) }

      expect { authorization.refresh("revoked") }.to raise_error(GoogleCalendar::AuthorizationRevoked)
    end

    it "raises TransientError when Google is down" do
      stubs.post("https://oauth2.googleapis.com/token") { [ 503, {}, "" ] }

      expect { authorization.refresh("refresh-1") }.to raise_error(GoogleCalendar::TransientError)
    end
  end

  describe "#revoke" do
    it "is best effort" do
      stubs.post("https://oauth2.googleapis.com/revoke") { raise Faraday::ConnectionFailed, "down" }

      expect(authorization.revoke("refresh-1")).to be(false)
    end
  end
end
