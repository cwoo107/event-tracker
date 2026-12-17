require "rails_helper"

RSpec.describe GoogleCalendar::EventPublisher do
  let(:client) { instance_double(GoogleCalendar::Client) }
  let(:event) { create(:event, :assigned) }

  def publish
    described_class.new(event, client: client).publish!
    event.reload
  end

  it "inserts a new Google event and stores its id" do
    allow(client).to receive(:insert_event).and_return(Google::Apis::CalendarV3::Event.new(id: "g-1"))

    publish

    expect(event.google_event_id).to eq("g-1")
    expect(event.google_synced_at).to be_present
    expect(client).to have_received(:insert_event).with(having_attributes(summary: event.title))
  end

  it "updates the existing Google event" do
    event.update_columns(google_event_id: "g-1")
    allow(client).to receive(:update_event).and_return(Google::Apis::CalendarV3::Event.new(id: "g-1"))

    publish

    expect(client).to have_received(:update_event).with("g-1", having_attributes(summary: event.title))
    expect(event.google_event_id).to eq("g-1")
  end

  it "re-inserts when the Google event was deleted on Google's side" do
    event.update_columns(google_event_id: "g-old")
    allow(client).to receive(:update_event).and_raise(GoogleCalendar::NotFound)
    allow(client).to receive(:insert_event).and_return(Google::Apis::CalendarV3::Event.new(id: "g-new"))

    expect(publish.google_event_id).to eq("g-new")
  end

  it "also publishes an all-day travel event when there's a travel day" do
    event.update!(overnight_approved: true, travel_date: event.starts_at.to_date - 1)
    allow(client).to receive(:insert_event) do |google_event|
      Google::Apis::CalendarV3::Event.new(id: google_event.start.date ? "g-travel" : "g-event")
    end

    publish

    expect(event.google_event_id).to eq("g-event")
    expect(event.google_travel_event_id).to eq("g-travel")
  end

  it "removes the travel event once the event no longer has a travel day" do
    event.update_columns(google_event_id: "g-event", google_travel_event_id: "g-travel")
    allow(client).to receive(:update_event).and_return(Google::Apis::CalendarV3::Event.new(id: "g-event"))
    allow(client).to receive(:delete_event).and_return(true)

    publish

    expect(client).to have_received(:delete_event).with("g-travel")
    expect(event.google_travel_event_id).to be_nil
  end

  it "deletes both Google events when the event is cancelled" do
    event.update_columns(google_event_id: "g-event", google_travel_event_id: "g-travel", status: Event.statuses[:cancelled])
    allow(client).to receive(:delete_event).and_return(true)

    publish

    expect(client).to have_received(:delete_event).with("g-event")
    expect(client).to have_received(:delete_event).with("g-travel")
    expect(event.google_event_id).to be_nil
    expect(event.google_travel_event_id).to be_nil
  end

  it "doesn't queue another push when it stores Google ids" do
    create(:google_calendar_connection, account: event.account)
    allow(client).to receive(:insert_event).and_return(Google::Apis::CalendarV3::Event.new(id: "g-1"))

    expect { publish }.not_to have_enqueued_job(GoogleCalendarPushJob)
  end
end
