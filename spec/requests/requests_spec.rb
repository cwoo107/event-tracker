require "rails_helper"

RSpec.describe "Requests", type: :request do
  let(:account) { create(:account) }
  let(:coordinator) { create(:user, :coordinator, account: account) }
  let(:native) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

  before { sign_in_as(coordinator) }

  describe "GET /requests" do
    it "lists only this account's events awaiting assignment, as phone cards and the desktop table" do
      waiting = create(:event, account: account, title: "Chico Locate Workshop", city: "Chico", estimated_attendees: 1200,
                               requester_organization: "Butte Builders", drive_time_seconds: 40 * 60, return_drive_time_seconds: 40 * 60)
      create(:event, :assigned, account: account, title: "Already hosted")
      create(:event, title: "Another account's request")

      get requests_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("1 event awaiting assignment")
      expect(Nokogiri::HTML(response.body).css("table a[href='#{event_path(waiting)}']").size).to eq(1)
      expect(response.body).not_to include("Already hosted", "Another account&#39;s request")

      card = Nokogiri::HTML(response.body).at_css("ul[aria-label='Requests awaiting assignment'] li")
      expect(card.text).to include("Chico", "1,200 expected", "1h 20m", "Jane Requester, Butte Builders", "Manual")
      expect(card.at_css("a[href='#{event_path(waiting)}']")).to be_present
      expect(card.at_css("a[href='#{candidates_event_path(waiting)}']").text).to eq("Review")
    end

    it "confirms an auto-assign from a card before notifying anyone" do
      waiting = create(:event, account: account, title: "Chico Locate Workshop")

      get requests_path

      button = Nokogiri::HTML(response.body).at_css("ul form[action='#{auto_assign_event_path(waiting)}'] button")
      expect(button["data-turbo-confirm"]).to include("Assign Chico Locate Workshop to the top-ranked liaison?")
      expect(button["data-native-haptic"]).to eq("impact")
    end

    it "shows a calm empty state when nothing is waiting" do
      get requests_path

      expect(response.body).to include("Nothing waiting on triage")
    end

    context "in the app" do
      it "puts adding a request in the navbar and hides the web header and button" do
        get requests_path, headers: native

        page = Nokogiri::HTML(response.body)
        navbar = page.at_css("[data-native-navbar='Requests']")
        expect(navbar.at_css("[data-native-button][data-native-href='#{new_event_path}'][data-native-icon='plus']")).to be_present
        expect(page.at_css("h1").attr("class")).to include("native:hidden")
        expect(page.at_css("a[href='#{new_event_path}'].native\\:hidden")).to be_present
      end
    end
  end
end
