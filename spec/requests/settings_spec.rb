require "rails_helper"

RSpec.describe "Assignment settings", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }

  before do
    account.seed_defaults!
    sign_in_as(admin)
  end

  describe "GET /settings/edit" do
    # button_to inside form_with nests a form, which the browser drops -
    # Reset then submitted the settings and Save sat outside any form.
    it "keeps Reset's form out of the settings form and joins Save to it by id" do
      get edit_settings_path

      page = Nokogiri::HTML5(response.body)
      settings_form = page.at_css("form#settings-form")
      expect(settings_form.css("form")).to be_empty
      expect(page.at_css("form[action='#{reset_settings_path}']").ancestors("form")).to be_empty
      expect(page.at_css("#settings-submit")["form"]).to eq("settings-form")
    end

    it "is a native form page with Save in the navbar and no duplicate heading in the app" do
      get edit_settings_path, headers: { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" }

      page = Nokogiri::HTML5(response.body)
      expect(page.at_css("[data-native-form]")).to be_present
      expect(page.at_css("[data-native-navbar='Assignment settings'] [data-native-submit-button]")["data-native-click"]).to eq("#settings-submit")
      expect(page.at_css("h1")["class"]).to include("native:hidden")
    end
  end

  describe "PATCH /settings" do
    it "saves and returns to the settings" do
      patch settings_path, params: { weights: { "drive_time" => "55" }, work_weeks_per_year: 44, weekly_target: 3 }

      expect(response).to redirect_to(edit_settings_path)
      expect(account.scoring_weights.find_by(criterion: "drive_time").weight).to eq(55)
    end
  end
end
