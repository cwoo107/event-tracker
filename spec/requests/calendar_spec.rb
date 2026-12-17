require "rails_helper"

RSpec.describe "Calendar", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:modal) { { "Turbo-Frame" => "modal" } }

  def at(date, hour)
    Date.parse(date).in_time_zone.change(hour: hour)
  end

  before do
    create(:assignment_setting, account: account)
    sign_in_as(admin)
  end

  describe "GET /calendar" do
    it "renders the month with the pop-up shell, day links, and event links that open in it" do
      event = create(:event, account: account, starts_at: at("2027-03-10", 10), ends_at: at("2027-03-10", 12))

      get calendar_path(year: 2027, month: 3)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('data-controller="modal"', 'id="modal"></turbo-frame>')
      expect(response.body).to include(%(href="#{new_event_path(date: "2027-03-10")}"), "New event on Wednesday, March 10")
      expect(response.body).to match(%r{<a[^>]*href="#{event_path(event)}"[^>]*data-turbo-frame="modal"|<a[^>]*data-turbo-frame="modal"[^>]*href="#{event_path(event)}"})
    end

    it "shows travel days as their own entries" do
      event = create(:event, account: account, title: "Chico expo", starts_at: at("2027-03-11", 10), ends_at: at("2027-03-11", 12),
                             overnight_approved: true, travel_date: Date.new(2027, 3, 10))
      event.assign_to!(liaison, by: admin)

      get calendar_path(year: 2027, month: 3)

      expect(response.body).to include("#{liaison.name} travel to Chico expo", "dashed #{liaison.color}")
    end

    it "links +N more to the day pop-up" do
      4.times { |i| create(:event, account: account, starts_at: at("2027-03-10", 8 + i), ends_at: at("2027-03-10", 9 + i)) }

      get calendar_path(year: 2027, month: 3)

      expect(response.body).to include("+1 more", calendar_day_path("2027-03-10"))
    end

    it "filters by host, and the legend pills carry the month" do
      mine = create(:event, account: account, title: "Mine", starts_at: at("2027-03-10", 10), ends_at: at("2027-03-10", 12))
      mine.assign_to!(liaison, by: admin)
      create(:event, account: account, title: "Theirs", starts_at: at("2027-03-11", 10), ends_at: at("2027-03-11", 12))

      get calendar_path(year: 2027, month: 3, liaison: liaison.id)

      expect(response.body).to include('title="Mine"')
      expect(response.body).not_to include('title="Theirs"')
      expect(response.body).to include(%(aria-current="page"), CGI.escapeHTML(calendar_path(year: 2027, month: 4, liaison: liaison.id)))
      expect(response.body).to include(%(href="#{CGI.escapeHTML(calendar_path(year: 2027, month: 3))}"))
    end

    context "with Google Calendar connected" do
      before { create(:google_calendar_connection, account: account) }

      it "shows Google items in Google's color, linked to their pop-up, with a legend entry" do
        external = create(:external_calendar_event, account: account, title: "Board meeting",
                                                    starts_at: at("2027-03-10", 9), ends_at: at("2027-03-10", 10))

        get calendar_path(year: 2027, month: 3)

        expect(response.body).to include(external_calendar_event_path(external), "background: #{ExternalCalendarEvent::COLOR}")
        expect(response.body).to include(ExternalCalendarEvent::SOURCE_LABEL)
        expect(response.body).not_to include("Connect Google Calendar")
      end
    end

    context "without Google Calendar" do
      it "offers admins a quiet link to the settings card and nothing else Google-related" do
        create(:external_calendar_event, account: account, starts_at: at("2027-03-10", 9), ends_at: at("2027-03-10", 10))

        get calendar_path(year: 2027, month: 3)

        expect(response.body).to include("Connect Google Calendar", account_users_path(anchor: "google-calendar"))
        expect(response.body).not_to include(ExternalCalendarEvent::COLOR)
      end

      it "shows non-admins nothing Google-related" do
        coordinator = create(:user, :coordinator, account: account)
        sign_in_as(coordinator)

        get calendar_path(year: 2027, month: 3)

        expect(response.body).not_to include("Connect Google Calendar", ExternalCalendarEvent::SOURCE_LABEL)
      end
    end

    it "never shows another account's events" do
      create(:event, account: create(:account), title: "Elsewhere", starts_at: at("2027-03-10", 10), ends_at: at("2027-03-10", 12))

      get calendar_path(year: 2027, month: 3)

      expect(response.body).not_to include("Elsewhere")
    end
  end

  describe "GET /calendar/:date" do
    it "lists every entry on the day in the pop-up" do
      titles = Array.new(4) do |i|
        create(:event, account: account, title: "Event #{i}", starts_at: at("2027-03-10", 8 + i), ends_at: at("2027-03-10", 9 + i)).title
      end

      get calendar_day_path("2027-03-10"), headers: modal

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<turbo-frame id="modal"', "Wednesday, March 10, 2027", "4 items", *titles)
      expect(response.body).to include(new_event_path(date: "2027-03-10"))
    end

    it "keeps the host filter" do
      create(:event, account: account, title: "Theirs", starts_at: at("2027-03-10", 10), ends_at: at("2027-03-10", 12))

      get calendar_day_path("2027-03-10", liaison: liaison.id), headers: modal

      expect(response.body).not_to include("Theirs")
      expect(response.body).to include("Nothing on the calendar this day.")
    end

    it "redirects to the month outside the pop-up" do
      get calendar_day_path("2027-03-10", liaison: liaison.id)

      expect(response).to redirect_to(calendar_path(year: 2027, month: 3, liaison: liaison.id))
    end

    it "404s an impossible date" do
      get calendar_day_path("2027-02-31"), headers: modal

      expect(response).to have_http_status(:not_found)
    end
  end
end
