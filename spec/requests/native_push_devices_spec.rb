require "rails_helper"

# Ruby Native's own endpoint (RubyNative::Push::DevicesController, mounted
# at /native) - exercised here to prove it's wired to this app's
# authentication via config.current_user_resolver.
RSpec.describe "Native push device registration", type: :request do
  let(:native_ios) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  let(:user) { create(:user, :liaison_role) }

  context "when signed in" do
    before { sign_in_as(user) }

    it "registers the device to the signed-in user" do
      expect {
        post "/native/push/devices", params: { token: "abc123", platform: "apple", name: "Caleb's iPhone" }, headers: native_ios
      }.to change(user.push_devices, :count).by(1)

      expect(response).to have_http_status(:ok)
      device = user.push_devices.last
      expect(device).to have_attributes(token: "abc123", platform: "apple", name: "Caleb's iPhone")
    end

    it "updates an already registered token instead of duplicating it" do
      device = create(:push_device, owner: user, token: "abc123", name: "Old name")

      expect {
        post "/native/push/devices", params: { token: "abc123", platform: "apple", name: "New name" }, headers: native_ios
      }.not_to change(ApplicationPushDevice, :count)

      expect(device.reload.name).to eq("New name")
    end

    it "registers an Android device" do
      post "/native/push/devices", params: { token: "fcm-token", platform: "google", name: "Pixel 9" },
                                   headers: { "User-Agent" => "Ruby Native Android/1.0/1 Android/16/BP2A RubyNative/0.21.4" }

      expect(response).to have_http_status(:ok)
      expect(user.push_devices.last.platform).to eq("google")
    end

    it "moves a token to whoever signs in on that phone next" do
      previous_owner = create(:user)
      create(:push_device, owner: previous_owner, token: "shared-phone")

      post "/native/push/devices", params: { token: "shared-phone", platform: "apple" }, headers: native_ios

      expect(response).to have_http_status(:ok)
      expect(previous_owner.push_devices).to be_empty
      expect(user.push_devices.pluck(:token)).to eq([ "shared-phone" ])
    end

    it "rejects a request without a token" do
      post "/native/push/devices", params: { platform: "apple" }, headers: native_ios

      expect(response).to have_http_status(:bad_request)
      expect(ApplicationPushDevice.count).to eq(0)
    end

    it "rejects an unknown platform" do
      post "/native/push/devices", params: { token: "abc123", platform: "windows" }, headers: native_ios

      expect(response).to have_http_status(:unprocessable_content)
      expect(ApplicationPushDevice.count).to eq(0)
    end
  end

  context "when signed out" do
    it "sends the app to sign in and registers nothing" do
      # Authentication#request_authentication builds new_session_path
      # inside the engine's controller, where only the engine's routes
      # resolve; it needs main_app.new_session_path.

      post "/native/push/devices", params: { token: "abc123", platform: "apple" }, headers: native_ios

      expect(response).to redirect_to("/session/new")
      expect(ApplicationPushDevice.count).to eq(0)
    end
  end
end
