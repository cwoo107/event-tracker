require "rails_helper"

# The layout's Ruby Native signals (NativeShellHelper): what the app is told
# on every page, and that browsers keep the web chrome.
RSpec.describe "Native app shell", type: :request do
  let(:ios_app) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  let(:account) { create(:account) }
  let(:user) { create(:user, :coordinator, account: account) }

  def identity_token(*parts)
    ApplicationController.helpers.native_identity_token(parts)
  end

  describe "signed in, in the app" do
    before { sign_in_as(user) }

    it "shows the tab bar, asks for push, and drops the web nav" do
      get requests_path, headers: ios_app

      expect(response.body).to include("data-native-tabs")
      expect(response.body).to include("data-native-push")
      expect(response.body).not_to include('aria-label="Menu"')
    end

    it "marks the page as in-app from the first paint and caps pinch zoom" do
      get requests_path, headers: ios_app

      expect(response.body).to match(/<html lang="en" data-native-app>/)
      expect(response.body).to include("viewport-fit=cover, maximum-scale=1")
    end

    it "identifies the user and the account, so switching organizations resets the app" do
      get requests_path, headers: ios_app

      expect(response.body).to include(%(data-native-identity="#{identity_token(user.id, account.id)}"))
    end

    it "keeps the identity on public pages instead of reading them as a sign-out" do
      get new_registration_path, headers: ios_app

      expect(response.body).to include(%(data-native-identity="#{identity_token(user.id, account.id)}"))
    end

    it "badges the Requests tab with the events awaiting assignment" do
      create_list(:event, 2, account: account)
      create(:event, account: account, status: :completed)
      create(:event) # another account's

      get requests_path, headers: ios_app

      expect(response.body).to include('data-native-badge-tab="2"')
    end

    it "clears the badge once nothing is waiting" do
      get requests_path, headers: ios_app

      expect(response.body).to include('data-native-badge-tab="0"')
    end

    it "doesn't badge a liaison, who can't work the queue" do
      liaison_user = create(:user, :liaison_role, account: account)
      create(:event, account: account)
      sign_in_as(liaison_user)

      get requests_path, headers: ios_app

      expect(response.body).to include('data-native-badge-tab="0"')
    end

    it "toasts a notice after a redirect" do
      other = create(:account, name: "North Coast")
      create(:account_membership, user: user, account: other)

      post account_switches_path(account_id: other.id), headers: ios_app
      follow_redirect!(headers: ios_app) while response.redirect?

      expect(response.body).to include('data-native-toast-message="Switched to North Coast."')
    end

    it "toasts an alert with a warning icon" do
      get new_liaison_path, headers: ios_app
      follow_redirect!(headers: ios_app)

      expect(response.body).to include('data-native-toast-message="Only admins can do that."')
      expect(response.body).to include('data-native-toast-icon="exclamationmark.circle.fill"')
    end
  end

  describe "signed out, in the app" do
    it "renders a blank identity, which is how the app learns of a sign-out" do
      get new_session_path, headers: ios_app

      expect(response.body).to include('data-native-identity=""')
    end

    it "shows no tab bar, push prompt or badge" do
      get new_session_path, headers: ios_app

      expect(response.body).not_to include("data-native-tabs")
      expect(response.body).not_to include("data-native-push")
      expect(response.body).not_to include("data-native-badge")
    end

    it "shows a failed sign-in inline beside the form, not as a toast too" do
      create(:user, :coordinator, account: account, email_address: "jo@example.com")

      post session_path, params: { email_address: "jo@example.com", password: "wrong" }, headers: ios_app
      follow_redirect!(headers: ios_app)

      expect(response.body).to include("Try another email address or password.")
      expect(response.body).to include('role="alert"')
      expect(response.body).not_to include("data-native-toast")
    end

    it "toasts a notice on the sign-in screen instead of showing it inline" do
      post passwords_path, params: { email_address: "nobody@example.com" }, headers: ios_app
      follow_redirect!(headers: ios_app)

      expect(response.body).to include("data-native-toast-message=\"If an account exists for that email, we&#39;ve sent reset instructions.\"")
      expect(response.body).not_to include('id="notice"')
    end
  end

  describe "in a browser" do
    it "keeps the web nav and sends no in-app signals" do
      sign_in_as(user)

      get requests_path

      expect(response.body).to include('aria-label="Menu"')
      expect(response.body).not_to include("data-native-tabs")
      expect(response.body).not_to include("data-native-badge")
      expect(response.body).not_to include("data-native-app")
      expect(response.body).not_to include("maximum-scale")
    end

    it "shows a notice inline on the sign-in page" do
      post passwords_path, params: { email_address: "nobody@example.com" }
      follow_redirect!

      expect(response.body).to include('id="notice"')
      expect(response.body).not_to include("data-native-toast")
    end
  end
end
