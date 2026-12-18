require "rails_helper"

RSpec.describe "More tab", type: :request do
  let(:ios_app) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  let(:account) { create(:account, name: "Sacramento Valley") }

  it "requires sign in" do
    get more_path

    expect(response).to redirect_to(new_session_path)
  end

  context "as a coordinator" do
    let(:user) { create(:user, :coordinator, account: account, name: "Jordan Rivera", job_title: "Outreach coordinator") }

    before { sign_in_as(user) }

    it "shows who is signed in, where, and as what" do
      get more_path, headers: ios_app

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("JR")
      expect(response.body).to include("Jordan Rivera")
      expect(response.body).to include("Outreach coordinator")
      expect(response.body).to include("Sacramento Valley")
      expect(response.body).to include("Coordinator")
      expect(response.body).to include('data-native-navbar="More"')
    end

    it "links everything the web nav offers beyond the tabs" do
      get more_path, headers: ios_app

      [ liaisons_path, dashboard_path, edit_settings_path, new_account_path, privacy_path, new_user_deletion_path ].each do |path|
        expect(response.body).to include(%(href="#{path}"))
      end
      expect(response.body).to include(%(action="#{session_path}"))
    end

    it "keeps account settings to admins, like the web nav" do
      get more_path, headers: ios_app

      expect(response.body).not_to include(%(href="#{account_users_path}"))
    end

    it "omits the liaison profile row for someone without one" do
      get more_path, headers: ios_app

      expect(response.body).not_to include("My liaison profile")
    end

    it "offers the user's other organizations to switch into, and only theirs" do
      other = create(:account, name: "North Coast")
      create(:account_membership, user: user, account: other)
      create(:account, name: "Somebody Else's Org")

      get more_path, headers: ios_app

      expect(response.body).to include("Switch to North Coast")
      expect(response.body).to include(%(action="#{account_switches_path(account_id: other.id)}"))
      expect(response.body).not_to include("Switch to Sacramento Valley")
      expect(response.body).not_to include("Somebody Else")
    end

    it "confirms before signing out, with a haptic" do
      get more_path, headers: ios_app

      expect(response.body).to include('data-turbo-confirm="Sign out of USAN Events on this device?"')
      expect(response.body).to include('data-native-haptic="warning"')
    end

    it "shows the app version in the app only" do
      get more_path, headers: ios_app
      expect(response.body).to include("USAN Events 1.0 (1)")

      get more_path
      expect(response.body).not_to include("USAN Events 1.0")
    end

    it "works as a page on the web, with the web nav" do
      get more_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<h1")
      expect(response.body).to include('aria-label="Menu"')
    end
  end

  context "as an admin" do
    it "links account settings" do
      sign_in_as(create(:user, :admin, account: account))

      get more_path, headers: ios_app

      expect(response.body).to include(%(href="#{account_users_path}"))
      expect(response.body).to include("Admin")
    end
  end

  context "as a liaison" do
    it "links their own liaison profile" do
      liaison = create(:liaison, account: account)
      sign_in_as(liaison.user)

      get more_path, headers: ios_app

      expect(response.body).to include("My liaison profile")
      expect(response.body).to include(%(href="#{liaison_path(liaison)}"))
    end
  end
end
