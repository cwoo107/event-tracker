require "rails_helper"

# The calendar's pop-up (turbo frame "modal"): new/create, show, and
# edit/update rendered inside it, while the full-page/map flows stay as
# they were.
RSpec.describe "Events in the calendar pop-up", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:event_type) { create(:event_type, account: account) }
  let(:modal) { { "Turbo-Frame" => "modal" } }

  before do
    create(:assignment_setting, account: account)
    sign_in_as(admin)
  end

  def event_params(**overrides)
    {
      title: "Chico expo", event_type_id: event_type.id,
      starts_at: "2027-03-10T10:00", ends_at: "2027-03-10T12:00",
      prep_minutes: 30, teardown_minutes: 30, latitude: 39.7285, longitude: -121.8375, city: "Chico"
    }.merge(overrides)
  end

  describe "new" do
    it "renders the form in the pop-up, prefilled 10:00-12:00 on the clicked day" do
      get new_event_path(date: "2027-03-10"), headers: modal

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<turbo-frame id="modal">', 'id="modal_title"', "New event", "Wednesday, March 10")
      expect(response.body).to include('value="2027-03-10T10:00:00"', 'value="2027-03-10T12:00:00"')
      expect(response.body).to include('data-action="modal#close"')
      expect(response.body).not_to include("<nav")
    end

    it "ignores a malformed date" do
      get new_event_path(date: "not-a-date"), headers: modal

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('value="2027')
    end

    it "keeps the full-page form, which also takes ?date=" do
      get new_event_path(date: "2027-03-10")

      expect(response.body).to include("New event request", 'value="2027-03-10T10:00:00"')
      expect(response.body).not_to include('<turbo-frame id="modal">')
    end

    it "renders the travel date field hidden and disabled until overnight is checked" do
      get new_event_path, headers: modal

      expect(response.body).to include('data-controller="travel-date"', 'name="event[travel_date]"')
      expect(response.body).to match(/<input[^>]*disabled="disabled"[^>]*name="event\[travel_date\]"|<input[^>]*name="event\[travel_date\]"[^>]*disabled="disabled"/)
    end
  end

  describe "create" do
    it "closes the pop-up by refreshing the calendar it came from" do
      expect { post events_path, params: { event: event_params }, headers: modal }.to change(account.events, :count).by(1)

      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include('<turbo-stream action="refresh"')
      expect(response.body).not_to include("request-id")
    end

    it "saves the travel date with an overnight stay" do
      post events_path, params: { event: event_params(overnight_approved: "1", travel_date: "2027-03-09") }, headers: modal

      expect(account.events.last).to have_attributes(overnight_approved: true, travel_date: Date.new(2027, 3, 9))
    end

    it "re-renders errors in the pop-up with a 422" do
      post events_path, params: { event: event_params(title: "") }, headers: modal

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('<turbo-frame id="modal">', "Fix the following before submitting")
    end

    it "still redirects to the event on the full page" do
      post events_path, params: { event: event_params }

      expect(response).to redirect_to(event_path(account.events.last))
    end
  end

  describe "show" do
    it "renders every detail section in the pop-up, with View on map and Edit staying in context" do
      event = create(:event, account: account, general_notes: "Park in lot B", overnight_approved: true,
                             starts_at: Time.zone.parse("2027-03-10 10:00"), ends_at: Time.zone.parse("2027-03-10 12:00"),
                             travel_date: Date.new(2027, 3, 9))

      get event_path(event), headers: modal

      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include('<turbo-frame id="modal">', 'id="modal_title"', event.title)
      expect(body).to include("Host", "Requester", "Park in lot B", "Photos", "Activity", "Travel day Tue, Mar 9")
      expect(body).to match(/href="#{event_path(event)}"[^>]*data-turbo-frame="_top"[^>]*>View on map|data-turbo-frame="_top"[^>]*href="#{event_path(event)}"[^>]*>View on map/)
      expect(body).to match(/<a[^>]*data-turbo-frame="modal"[^>]*href="#{edit_event_path(event)}"|<a[^>]*href="#{edit_event_path(event)}"[^>]*data-turbo-frame="modal"/)
      expect(body.scan(%(id="#{ActionView::RecordIdentifier.dom_id(event, :photos)}")).size).to eq(1)
    end

    it "leaves the map screen's detail panel as it was" do
      event = create(:event, account: account)

      get event_path(event)

      expect(response.body).to include('id="event_detail"')
      expect(response.body).not_to include("View on map", 'id="modal_title"')
    end

    it "can't open another account's event" do
      other = create(:event, account: create(:account))

      get event_path(other), headers: modal

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "edit and update" do
    let(:event) { create(:event, account: account) }

    it "renders the edit form in the pop-up, submitting within it" do
      get edit_event_path(event), headers: modal

      expect(response.body).to include('<turbo-frame id="modal">', 'id="modal_title"', "Edit event", 'data-turbo-frame="modal"')
      expect(response.body).not_to include('data-turbo-frame="_top"')
      expect(response.body).not_to include('id="event_detail"')
    end

    it "refreshes the calendar on save" do
      patch event_path(event), params: { event: { title: "Renamed" } }, headers: modal

      expect(event.reload.title).to eq("Renamed")
      expect(response.body).to include('<turbo-stream action="refresh"')
    end

    it "re-renders errors in the pop-up with a 422" do
      patch event_path(event), params: { event: { title: "" } }, headers: modal

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('<turbo-frame id="modal">', "Fix the following before saving")
    end

    it "keeps the map screen's edit flow (full-page form, redirect on save)" do
      get edit_event_path(event)
      expect(response.body).to include('id="event_detail"', 'data-turbo-frame="_top"')

      patch event_path(event), params: { event: { title: "Renamed" } }
      expect(response).to redirect_to(event_path(event))
    end

    it "can't update another account's event" do
      other = create(:event, account: create(:account), title: "Theirs")

      patch event_path(other), params: { event: { title: "Mine now" } }, headers: modal

      expect(response).to have_http_status(:not_found)
      expect(other.reload.title).to eq("Theirs")
    end
  end

  describe "converting a Google Calendar item" do
    let!(:connection) { create(:google_calendar_connection, account: account) }
    let(:external) do
      create(:external_calendar_event, account: account, google_event_id: "g-ext", title: "Board meeting",
                                       starts_at: Time.zone.parse("2027-03-10 09:00"), ends_at: Time.zone.parse("2027-03-10 10:00"))
    end

    it "shows the prefilled form in the pop-up, with a way back to the item" do
      get new_event_path(external_calendar_event_id: external.id), headers: modal

      expect(response.body).to include('<turbo-frame id="modal">', "Convert to event", 'value="Board meeting"')
      expect(response.body).to include(%(id="external_calendar_event_id" value="#{external.id}"), external_calendar_event_path(external))
    end

    it "adopts the Google event and refreshes the calendar, which then shows the app event instead" do
      post events_path, params: { event: event_params(title: "Board meeting", starts_at: "2027-03-10T09:00", ends_at: "2027-03-10T10:00"),
                                  external_calendar_event_id: external.id }, headers: modal

      expect(response.body).to include('<turbo-stream action="refresh"')
      expect(account.events.last.google_event_id).to eq("g-ext")
      expect(ExternalCalendarEvent.exists?(external.id)).to be(false)

      get calendar_path(year: 2027, month: 3)
      expect(response.body).to include('title="Board meeting"')
      expect(response.body).not_to include(external_calendar_event_path(external))
    end
  end
end
