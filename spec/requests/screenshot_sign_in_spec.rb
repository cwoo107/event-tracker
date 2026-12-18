require "rails_helper"

# Exercises ScreenshotSignIn through the gem's real endpoint, the way Ruby
# Native's capture device reaches it.
RSpec.describe "Screenshot sign in", type: :request do
  let(:account) { create(:account) }
  let!(:demo_user) { create(:user, :coordinator, account: account, email_address: "screenshots@usan.example") }

  around do |example|
    key, sign_in = RubyNative.screenshot_key, RubyNative.screenshot_sign_in
    RubyNative.screenshot_key = "screenshot-key"
    RubyNative.screenshot_sign_in = ->(helper) { ScreenshotSignIn.new("screenshots@usan.example").call(helper) }
    example.run
  ensure
    RubyNative.screenshot_key, RubyNative.screenshot_sign_in = key, sign_in
  end

  it "signs the capture in as the demo user with a real session in their account" do
    expect {
      get "/native/screenshots/session", params: { ruby_native_screenshot_key: "screenshot-key", return_to: "/calendar" }
    }.to change(demo_user.sessions, :count).by(1)

    expect(response).to redirect_to("/calendar")
    expect(demo_user.sessions.last.account).to eq(account)

    # A literal path: after an engine request, route helpers carry its /native prefix.
    get "/calendar"
    expect(response).to have_http_status(:ok)
  end

  it "signs nobody in with the wrong key" do
    expect {
      get "/native/screenshots/session", params: { ruby_native_screenshot_key: "guess" }
    }.not_to change(Session, :count)

    expect(response).to have_http_status(:unauthorized)
  end

  it "is switched off when no key is configured" do
    RubyNative.screenshot_key = nil

    get "/native/screenshots/session", params: { ruby_native_screenshot_key: "screenshot-key" }

    expect(response).to have_http_status(:not_found)
  end
end
