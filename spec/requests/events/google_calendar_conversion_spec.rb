require "rails_helper"

# Converting a Google-originated event (ExternalCalendarEvent) into an app
# Event via the new-event form.
RSpec.describe "Converting a Google Calendar event", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:event_type) { create(:event_type, account: account) }
  let!(:connection) { create(:google_calendar_connection, account: account) }
  let(:external) do
    create(:external_calendar_event, account: account, google_event_id: "g-ext", title: "Board meeting",
                                     location: "City Hall, 1 Main St, Chico, CA", description: "Bring slides")
  end

  before do
    create(:assignment_setting, account: account)
    sign_in_as(admin)
  end

  def event_params
    {
      title: "Board meeting", event_type_id: event_type.id,
      starts_at: 1.week.from_now.change(hour: 10), ends_at: 1.week.from_now.change(hour: 12),
      prep_minutes: 30, teardown_minutes: 30, latitude: 39.7285, longitude: -121.8375, city: "Chico"
    }
  end

  it "prefills the new-event form and carries the id through" do
    get new_event_path(external_calendar_event_id: external.id)

    expect(response.body).to include('value="Board meeting"', 'value="City Hall"', "1 Main St, Chico, CA", "Bring slides")
    expect(response.body).to include(%(id="external_calendar_event_id" value="#{external.id}"))
  end

  it "adopts the Google event on create, with exactly one push" do
    expect { post events_path, params: { event: event_params, external_calendar_event_id: external.id } }
      .to have_enqueued_job(GoogleCalendarPushJob).exactly(:once)

    event = account.events.order(:id).last
    expect(event.google_event_id).to eq("g-ext")
    expect(ExternalCalendarEvent.exists?(external.id)).to be(false)
  end

  it "keeps the Google event unconverted when the event doesn't save" do
    post events_path, params: { event: event_params.merge(title: ""), external_calendar_event_id: external.id }

    expect(response).to have_http_status(:unprocessable_content)
    expect(external.reload).to be_persisted
    expect(response.body).to include(%(id="external_calendar_event_id" value="#{external.id}"))
  end

  it "404s for another account's Google event" do
    other = create(:external_calendar_event)

    get new_event_path(external_calendar_event_id: other.id)
    expect(response).to have_http_status(:not_found)

    expect { post events_path, params: { event: event_params, external_calendar_event_id: other.id } }
      .not_to change(Event, :count)
    expect(other.reload).to be_persisted
  end
end
