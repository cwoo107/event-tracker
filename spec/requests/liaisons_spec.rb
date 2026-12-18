require "rails_helper"

RSpec.describe "Liaisons", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account, region: "Far North", home_city: "Redding") }
  let(:native) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  # Advanced Mode runs on Hotwire Native, which adds its own name to the
  # user agent - that's what turbo-rails' recede/refresh responses key off.
  let(:hotwire_native) { { "User-Agent" => "Hotwire Native iOS; Turbo Native iOS; Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

  before do
    create(:assignment_setting, account: account)
    sign_in_as(admin)
  end

  describe "GET /liaisons" do
    it "lists the roster with region and home city for the phone layout" do
      liaison

      get liaisons_path

      row = Nokogiri::HTML(response.body).at_css("a[href='#{liaison_path(liaison)}']")
      expect(row.text).to include(liaison.name, "Far North | Redding")
    end

    it "moves New liaison to the navbar in the app, for admins only" do
      get liaisons_path, headers: native

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("[data-native-navbar='Liaisons'] [data-native-href='#{new_liaison_path}']")).to be_present
      expect(page.at_css("a#new-liaison").parent["class"]).to include("native-hidden")

      sign_in_as(liaison.user)
      get liaisons_path, headers: native

      expect(response.body).not_to include(new_liaison_path)
    end

    it "fills the screen with a class, not an inline height" do
      get liaisons_path

      expect(response.body).to include("md:h-app-screen")
      expect(response.body).not_to include("calc(100vh")
    end
  end

  describe "GET /liaisons/:id" do
    it "offers email and lists upcoming time off" do
      create(:liaison_time_off, liaison: liaison, starts_on: 3.days.from_now.to_date, ends_on: 5.days.from_now.to_date, reason: "Family trip")

      get liaison_path(liaison)

      expect(response.body).to include("mailto:#{liaison.email_address}", "Time off", "Family trip | 3 days")
    end

    it "puts Edit and a destructive Delete in the app's navbar and drops the web back link" do
      get liaison_path(liaison), headers: native

      page = Nokogiri::HTML(response.body)
      navbar = page.at_css("[data-native-navbar='#{liaison.name}']")
      expect(navbar.at_css("[data-native-title='Edit'][data-native-href='#{edit_liaison_path(liaison)}']")).to be_present
      delete_item = navbar.at_css("[data-native-menu-item][data-native-destructive]")
      expect(delete_item["data-native-click"]).to eq("#delete-liaison")
      expect(page.at_css("button#delete-liaison")["data-native-haptic"]).to eq("warning")
      expect(page.at_css("a[href='#{liaisons_path}'].native\\:hidden")).to be_present
    end

    it "offers no Delete for a liaison with assignment history, and nothing to edit someone else's profile" do
      create(:event, account: account).assign_to!(liaison, by: admin)
      get liaison_path(liaison), headers: native
      expect(response.body).not_to include("data-native-destructive")

      other = create(:liaison, account: account)
      sign_in_as(other.user)
      get liaison_path(liaison), headers: native
      expect(response.body).not_to include(edit_liaison_path(liaison), "delete-liaison")
    end

    it "shows a deleted member's kept profile as history: no email to write to, nothing to edit" do
      create(:assignment, event: create(:event, account: account, status: :completed), liaison: liaison)
      UserDeletion.new(liaison.user).perform!

      [ {}, native ].each do |headers|
        get liaison_path(liaison), headers: headers

        expect(response).to have_http_status(:ok)
        expect(response.body).to include(UserDeletion::FORMER_MEMBER_NAME)
        expect(response.body).not_to include("mailto:", "deleted.invalid", edit_liaison_path(liaison))
      end
    end

    # Below md the web hides the roster beside a profile, and the app is
    # always below md - so the app doesn't render it (or assess every
    # liaison's risk for it) at all. The desktop web keeps it.
    it "renders the roster sidebar on the web only" do
      teammate = create(:liaison, account: account)

      get liaison_path(liaison)
      expect(response.body).to include(liaison_path(teammate))

      get liaison_path(liaison), headers: native
      expect(response.body).not_to include(liaison_path(teammate))
    end
  end

  describe "GET /liaisons/:id/edit" do
    it "won't edit a deleted member's kept profile" do
      create(:assignment, event: create(:event, account: account, status: :completed), liaison: liaison)
      UserDeletion.new(liaison.user).perform!

      get edit_liaison_path(liaison)

      expect(response).to redirect_to(liaison_path(liaison))
      expect(flash[:alert]).to eq("This profile belongs to a former member and can't be edited.")
    end

    it "is a native form page with Save in the navbar" do
      get edit_liaison_path(liaison), headers: native

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("[data-native-form]")).to be_present
      expect(page.at_css("[data-native-submit-button]")["data-native-click"]).to eq("#liaison-submit")
      expect(page.at_css("input#liaison-submit")).to be_present
    end
  end

  describe "PATCH /liaisons/:id" do
    it "redirects to the profile on the web" do
      patch liaison_path(liaison), params: { liaison: { home_city: "Chico" } }

      expect(response).to redirect_to(liaison_path(liaison))
      expect(liaison.reload.home_city).to eq("Chico")
    end

    it "closes the edit modal and refreshes the profile in the app" do
      patch liaison_path(liaison), params: { liaison: { home_city: "Chico" } }, headers: hotwire_native

      expect(response.location).to start_with(turbo_refresh_historical_location_url)
    end
  end

  describe "DELETE /liaisons/:id" do
    it "returns to the roster on the web" do
      delete liaison_path(liaison)

      expect(response).to redirect_to(liaisons_path)
      expect(response).to have_http_status(:see_other)
      expect(Liaison.exists?(liaison.id)).to be(false)
    end

    it "pops the deleted profile in the app instead of pushing another roster" do
      delete liaison_path(liaison), headers: hotwire_native

      expect(response.location).to start_with(turbo_recede_historical_location_url)
      expect(response.location).to include("notice=Liaison+removed.")
    end

    it "keeps the note a liaison wrote, credited to a former member, rather than failing" do
      note = Note.create!(event: create(:event, account: account), author: liaison.user, body: "Booth is by gate B.")

      delete liaison_path(liaison)

      expect(response).to redirect_to(liaisons_path)
      expect(Liaison.exists?(liaison.id)).to be(false)
      expect(note.reload.author).to be_former_member
    end

    it "removes a liaison who ticked off a material item" do
      create(:event_material_item, event: create(:event, account: account), checked: true, checked_by: liaison.user)

      delete liaison_path(liaison)

      expect(response).to redirect_to(liaisons_path)
      expect(User.exists?(liaison.user_id)).to be(false)
    end

    it "only takes away this organization when the person belongs to another one too" do
      other_account = create(:account)
      create(:account_membership, user: liaison.user, account: other_account, role: :coordinator)
      create(:event_material_item, event: create(:event, account: account), checked: true, checked_by: liaison.user)
      here = liaison.user.sessions.create!(account: account)
      there = liaison.user.sessions.create!(account: other_account)

      delete liaison_path(liaison)

      user = liaison.user.reload
      expect(Liaison.exists?(liaison.id)).to be(false)
      expect(user.name).not_to eq(UserDeletion::FORMER_MEMBER_NAME)
      expect(user.accounts).to eq([ other_account ])
      expect(Session.exists?(here.id)).to be(false)
      expect(Session.exists?(there.id)).to be(true)
    end
  end
end
