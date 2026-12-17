require "rails_helper"

RSpec.describe GoogleCalendar::EventPayload do
  let(:event) do
    create(:event, :assigned, title: "Ag Field Day", venue_name: "Fairgrounds", address: "1 Fair Way",
                              city: "Woodland", state: "CA", zip: "95695", estimated_attendees: 120,
                              general_notes: "Park in lot B",
                              starts_at: Time.zone.local(2027, 3, 4, 10), ends_at: Time.zone.local(2027, 3, 4, 12))
  end

  before { allow(AppCredentials).to receive(:app_host).and_return("events.example.com") }

  describe "the event itself" do
    subject(:google_event) { described_class.new(event).to_google }

    it "carries the title, location, and wall-clock times in the calendar zone" do
      expect(google_event.summary).to eq("Ag Field Day")
      expect(google_event.location).to eq("Fairgrounds, 1 Fair Way, Woodland, CA 95695")
      expect(google_event.start.date_time.hour).to eq(10)
      expect(google_event.start.time_zone).to eq("America/Los_Angeles")
      expect(google_event.end.date_time.hour).to eq(12)
    end

    it "describes type, status, hosts, attendance, notes, and links back to the app" do
      host = event.primary_host

      expect(google_event.description).to include("Type: #{event.event_type.name}", "Status: Assigned",
                                                  "Hosts: #{host.name} (primary)", "Attendance: 120",
                                                  "Park in lot B", "https://events.example.com/events/#{event.id}")
    end

    it "is tagged as an app event" do
      expect(google_event.extended_properties.private).to eq("usan_event_id" => event.id.to_s, "usan_kind" => "event")
    end

    it "leaves the link out when APP_HOST isn't set" do
      allow(AppCredentials).to receive(:app_host).and_return(nil)

      expect(google_event.description).not_to include("View in USAN Events")
    end
  end

  describe "the travel day" do
    subject(:google_event) { described_class.new(event, kind: :travel).to_google }

    before { event.update!(overnight_approved: true, travel_date: Date.new(2027, 3, 3)) }

    it "is an all-day event on the travel date titled for the host" do
      expect(google_event.summary).to eq("#{event.primary_host.name} travel to Ag Field Day")
      expect(google_event.start.date).to eq(Date.new(2027, 3, 3))
      expect(google_event.end.date).to eq(Date.new(2027, 3, 4))
      expect(google_event.start.date_time).to be_nil
      expect(google_event.location).to be_nil
      expect(google_event.extended_properties.private["usan_kind"]).to eq("travel")
    end
  end
end
