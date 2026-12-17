require "rails_helper"

RSpec.describe "Events", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }

  before { sign_in_as(admin) }

  it "labels estimated attendees as Attendance and offers a notes box on the new form" do
    get new_event_path

    expect(response.body).to include("Attendance")
    expect(response.body).not_to include("Expected attendees")
    expect(response.body).to include('name="event[general_notes]"')
  end

  it "saves general notes and shows them on the detail panel with line breaks preserved" do
    event = create(:event, account: account)

    patch event_path(event), params: { event: { general_notes: "Park in lot B\nAsk for Dana" } }
    get event_path(event)

    expect(event.reload.general_notes).to eq("Park in lot B\nAsk for Dana")
    expect(response.body).to include("whitespace-pre-line")
    expect(response.body).to include("Park in lot B\nAsk for Dana")
  end

  it "hides the notes section when blank" do
    event = create(:event, account: account, general_notes: nil)

    get event_path(event)

    expect(response.body).not_to include("whitespace-pre-line")
  end

  it "permits travel_date and previous_event_id" do
    earlier = create(:event, account: account, starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)
    event = create(:event, account: account)

    patch event_path(event), params: { event: { overnight_approved: "1", travel_date: (event.starts_at.to_date - 1).to_s, previous_event_id: earlier.id } }

    event.reload
    expect(event.travel_date).to eq(event.starts_at.to_date - 1)
    expect(event.previous_event).to eq(earlier)
  end
end
