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

    describe "the phone layout" do
      let(:phone) { Nokogiri::HTML(response.body).at_css("turbo-frame#calendar_phone") }

      it "is one frame of tappable days that reload only the frame, with the chosen day's agenda" do
        event = create(:event, account: account, title: "Chico expo", city: "Chico", starts_at: at("2027-03-18", 9), ends_at: at("2027-03-18", 11))
        event.assign_to!(liaison, by: admin)
        create(:event, account: account, title: "Other day", starts_at: at("2027-03-19", 9), ends_at: at("2027-03-19", 11))

        get calendar_path(year: 2027, month: 3, day: "2027-03-18")

        expect(phone["target"]).to eq("_top")
        day = phone.at_css("a[href='#{calendar_path(year: 2027, month: 3, day: "2027-03-18")}']")
        expect(day["data-turbo-frame"]).to eq("calendar_phone")
        expect(day["aria-current"]).to eq("date")
        expect(day["aria-label"]).to eq("Thursday, March 18, 1 item")
        expect(day.css("span[style*='#{liaison.color}']").size).to eq(1)

        agenda = phone.at_css("section[aria-labelledby='calendar-agenda-heading']")
        expect(agenda.text).to include("Thursday, March 18", "Chico expo", "Chico")
        expect(agenda.text).not_to include("Other day")
        expect(agenda.at_css("a[href='#{event_path(event)}']")).to be_present
        expect(agenda.at_css("a#calendar-new-event")["href"]).to eq(new_event_path(date: "2027-03-18"))
      end

      it "lists travel days and opens Google items in their pop-up" do
        create(:google_calendar_connection, account: account)
        external = create(:external_calendar_event, account: account, title: "Board meeting", starts_at: at("2027-03-10", 9), ends_at: at("2027-03-10", 10))
        create(:event, account: account, title: "Chico expo", starts_at: at("2027-03-11", 10), ends_at: at("2027-03-11", 12),
                       overnight_approved: true, travel_date: Date.new(2027, 3, 10))

        get calendar_path(year: 2027, month: 3, day: "2027-03-10")

        agenda = phone.at_css("section[aria-labelledby='calendar-agenda-heading']")
        expect(agenda.text).to include("Travel to Chico expo", "Travel day", "Board meeting", ExternalCalendarEvent::SOURCE_LABEL)
        expect(agenda.at_css("a[href='#{external_calendar_event_path(external)}']")["data-turbo-frame"]).to eq("modal")
      end

      # The app has no pop-up; aimed at a missing "modal" frame, the link
      # would load into calendar_phone and fail with "Content missing".
      it "opens Google items as their own screen in the app" do
        create(:google_calendar_connection, account: account)
        external = create(:external_calendar_event, account: account, title: "Board meeting", starts_at: at("2027-03-10", 9), ends_at: at("2027-03-10", 10))

        get calendar_path(year: 2027, month: 3, day: "2027-03-10"), headers: { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" }

        link = phone.at_css("section[aria-labelledby='calendar-agenda-heading'] a[href='#{external_calendar_event_path(external)}']")
        expect(link["data-turbo-frame"]).to be_nil
      end

      it "steps months and filters hosts inside the frame, keeping the filter" do
        get calendar_path(year: 2027, month: 3, liaison: liaison.id)

        next_month = phone.at_css("a[aria-label='Next month']")
        expect(next_month["href"]).to eq(calendar_path(year: 2027, month: 4, liaison: liaison.id))
        expect(next_month["data-turbo-frame"]).to eq("calendar_phone")
        expect(next_month["data-turbo-action"]).to eq("replace")
        expect(phone.at_css("nav a[data-turbo-frame='calendar_phone']")).to be_present
      end

      it "doesn't promote frame visits to history in the app, and adds events from the navbar" do
        get calendar_path(year: 2027, month: 3, day: "2027-03-18"), headers: { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" }

        expect(phone.at_css("a[aria-label='Next month']")["data-turbo-action"]).to be_nil
        button = Nokogiri::HTML(response.body).at_css("[data-native-navbar='Calendar'] [data-native-button]")
        expect(button["data-native-click"]).to eq("#calendar-new-event")
        expect(phone.at_css("#calendar-new-event").ancestors("div").first["class"]).to include("native-hidden")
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

    it "redirects to the month, open on that day's agenda, outside the pop-up" do
      get calendar_day_path("2027-03-10", liaison: liaison.id)

      expect(response).to redirect_to(calendar_path(year: 2027, month: 3, day: "2027-03-10", liaison: liaison.id))
    end

    it "404s an impossible date" do
      get calendar_day_path("2027-02-31"), headers: modal

      expect(response).to have_http_status(:not_found)
    end
  end
end
