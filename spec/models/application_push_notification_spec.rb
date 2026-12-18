require "rails_helper"

RSpec.describe ApplicationPushNotification do
  describe ".configured_platforms" do
    let(:apns_env) do
      { "APNS_KEY_ID" => "ABC123DEFG", "APNS_TEAM_ID" => "TEAM123456", "APNS_TOPIC" => "org.usan.events",
        "APNS_ENCRYPTION_KEY" => "-----BEGIN PRIVATE KEY-----\\nMIGT\\n-----END PRIVATE KEY-----" }
    end
    let(:fcm_env) do
      { "FCM_PROJECT_ID" => "usan-events",
        "FCM_ENCRYPTION_KEY" => { type: "service_account", private_key: "-----BEGIN PRIVATE KEY-----\nMIEv\n" }.to_json }
    end

    def with_env(vars)
      original = ENV.to_h.slice(*(apns_env.keys + fcm_env.keys))
      (apns_env.keys + fcm_env.keys).each { |key| ENV.delete(key) }
      vars.each { |key, value| ENV[key] = value }
      yield
    ensure
      (apns_env.keys + fcm_env.keys).each { |key| ENV.delete(key) }
      original.each { |key, value| ENV[key] = value }
    end

    it "is empty with no credentials in the environment, without raising" do
      with_env({}) { expect(described_class.configured_platforms).to eq([]) }
    end

    it "turns on a platform only once all of its variables are set" do
      with_env(apns_env.except("APNS_TOPIC")) { expect(described_class.configured_platforms).to eq([]) }
      with_env(apns_env) { expect(described_class.configured_platforms).to eq([ "apple" ]) }
      with_env(apns_env.merge(fcm_env)) { expect(described_class.configured_platforms).to contain_exactly("apple", "google") }
    end

    it "restores newlines in a .p8 key pasted on one line, and passes the FCM JSON through intact" do
      with_env(apns_env.merge(fcm_env)) do
        config = ActionPushNative.config

        expect(config.dig(:apple, :encryption_key)).to eq("-----BEGIN PRIVATE KEY-----\nMIGT\n-----END PRIVATE KEY-----")
        expect(config.dig(:apple, :topic)).to eq("org.usan.events")
        expect(JSON.parse(config.dig(:google, :encryption_key))["private_key"]).to eq("-----BEGIN PRIVATE KEY-----\nMIEv\n")
      end
    end
  end

  it "never sends from the test environment" do
    expect(described_class.enabled).to be(false)
  end
end
