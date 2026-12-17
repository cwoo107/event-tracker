require "rails_helper"

RSpec.describe ExternalCalendarEvent, type: :model do
  subject { create(:external_calendar_event) }

  it { is_expected.to belong_to(:account) }
  it { is_expected.to validate_presence_of(:google_event_id) }
  it { is_expected.to validate_uniqueness_of(:google_event_id).scoped_to(:account_id) }

  describe ".overlapping" do
    it "returns events that overlap the range" do
      account = create(:account)
      inside = create(:external_calendar_event, account: account, starts_at: Time.zone.local(2027, 1, 5, 9), ends_at: Time.zone.local(2027, 1, 5, 10))
      create(:external_calendar_event, account: account, starts_at: Time.zone.local(2027, 2, 5, 9), ends_at: Time.zone.local(2027, 2, 5, 10))

      range = Time.zone.local(2027, 1, 1)..Time.zone.local(2027, 1, 31)
      expect(account.external_calendar_events.overlapping(range)).to contain_exactly(inside)
    end
  end

  it "has a fixed Google color" do
    expect(build(:external_calendar_event).color).to eq(ExternalCalendarEvent::COLOR)
  end

  describe "#to_event_attributes" do
    it "prefills title, times, venue, address, and notes" do
      external = build(:external_calendar_event, title: "Board meeting", description: "Bring slides",
                                                 location: "Community Center, 123 Main St, Sacramento, CA 95814",
                                                 starts_at: Time.zone.local(2027, 1, 5, 9), ends_at: Time.zone.local(2027, 1, 5, 10))

      expect(external.to_event_attributes).to eq(
        title: "Board meeting", starts_at: Time.zone.local(2027, 1, 5, 9), ends_at: Time.zone.local(2027, 1, 5, 10),
        venue_name: "Community Center", address: "123 Main St, Sacramento, CA 95814", general_notes: "Bring slides"
      )
    end

    it "treats a location starting with a street number as all address" do
      external = build(:external_calendar_event, location: "123 Main St, Sacramento, CA")

      expect(external.to_event_attributes).to include(address: "123 Main St, Sacramento, CA")
      expect(external.to_event_attributes).not_to have_key(:venue_name)
    end

    it "gives an all-day item working hours on its first day" do
      external = build(:external_calendar_event, all_day: true, starts_at: Time.zone.local(2027, 1, 5),
                                                 ends_at: Time.zone.local(2027, 1, 5).end_of_day)

      expect(external.to_event_attributes).to include(starts_at: Time.zone.local(2027, 1, 5, 9), ends_at: Time.zone.local(2027, 1, 5, 17))
    end
  end
end
