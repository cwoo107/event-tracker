require "rails_helper"

RSpec.describe GoogleCalendar::IncomingItems do
  let(:account) { create(:account) }
  let!(:connection) { create(:google_calendar_connection, account: account) }
  let(:incoming) { described_class.new(account) }

  describe "items that came from Google" do
    it "imports a new item as an ExternalCalendarEvent" do
      starts_at = Time.zone.local(2027, 2, 10, 14)
      item = google_item(id: "g-1", summary: "Board meeting", starts_at: starts_at, ends_at: starts_at + 2.hours,
                         location: "City Hall, 1 Main St", description: "Quarterly")

      incoming.apply([ item ])

      external = account.external_calendar_events.find_by!(google_event_id: "g-1")
      expect(external).to have_attributes(title: "Board meeting", starts_at: starts_at, ends_at: starts_at + 2.hours,
                                          location: "City Hall, 1 Main St", description: "Quarterly", all_day: false,
                                          html_link: "https://calendar.google.com/event?eid=g-1")
    end

    it "updates an existing ExternalCalendarEvent in place" do
      create(:external_calendar_event, account: account, google_event_id: "g-1", title: "Old")

      expect { incoming.apply([ google_item(id: "g-1", summary: "New") ]) }.not_to change(ExternalCalendarEvent, :count)
      expect(account.external_calendar_events.find_by!(google_event_id: "g-1").title).to eq("New")
    end

    it "stores all-day items as covering whole days without spilling into the next" do
      incoming.apply([ google_item(id: "g-1", all_day_on: Date.new(2027, 2, 10)) ])

      external = account.external_calendar_events.find_by!(google_event_id: "g-1")
      expect(external.all_day).to be(true)
      expect(external.starts_at).to eq(Time.zone.local(2027, 2, 10))
      expect(external.ends_at.to_date).to eq(Date.new(2027, 2, 10))
    end

    it "removes the ExternalCalendarEvent when cancelled in Google" do
      create(:external_calendar_event, account: account, google_event_id: "g-1")

      expect { incoming.apply([ google_cancelled_item("g-1") ]) }.to change(ExternalCalendarEvent, :count).by(-1)
    end

    it "never touches another account's rows" do
      other = create(:external_calendar_event, google_event_id: "g-1", title: "Theirs")

      incoming.apply([ google_item(id: "g-1", summary: "Ours") ])

      expect(other.reload.title).to eq("Theirs")
      expect(account.external_calendar_events.find_by!(google_event_id: "g-1").title).to eq("Ours")
    end
  end

  describe "items that are app events" do
    let!(:event) { create(:event, account: account, title: "Ag Day", google_event_id: "g-app") }

    it "copies Google edits to the title and times back to the event" do
      new_start = event.starts_at + 1.day
      item = google_item(id: "g-app", summary: "Ag Day (moved)", starts_at: new_start, ends_at: new_start + 3.hours,
                         usan: { "usan_kind" => "event", "usan_event_id" => event.id.to_s })

      incoming.apply([ item ])

      expect(event.reload).to have_attributes(title: "Ag Day (moved)", starts_at: new_start, ends_at: new_start + 3.hours)
      expect(ExternalCalendarEvent.count).to eq(0)
    end

    it "recomputes drive legs when Google moves the event, as an edit in the app would" do
      new_start = event.starts_at + 1.day
      item = google_item(id: "g-app", summary: event.title, starts_at: new_start, ends_at: new_start + 2.hours)

      expect { incoming.apply([ item ]) }.to have_enqueued_job(RefreshDriveTimeJob).with(event.id)
    end

    it "doesn't recompute drive legs for a title-only edit" do
      item = google_item(id: "g-app", summary: "Renamed", starts_at: event.starts_at, ends_at: event.ends_at)

      expect { incoming.apply([ item ]) }.not_to have_enqueued_job(RefreshDriveTimeJob)
    end

    it "doesn't push the Google edit back to Google (no ping-pong)" do
      item = google_item(id: "g-app", summary: "Renamed in Google", starts_at: event.starts_at, ends_at: event.ends_at)

      expect { incoming.apply([ item ]) }.not_to have_enqueued_job(GoogleCalendarPushJob)
      expect(event.reload.title).to eq("Renamed in Google")
    end

    it "leaves the event untouched when nothing differs (our own push echoing back)" do
      item = google_item(id: "g-app", summary: event.title, starts_at: event.starts_at, ends_at: event.ends_at)

      expect { incoming.apply([ item ]) }.not_to(change { event.reload.updated_at })
    end

    it "just unlinks the event when it's deleted in Google" do
      incoming.apply([ google_cancelled_item("g-app") ])

      expect(event.reload.google_event_id).to be_nil
      expect(event).not_to be_cancelled
    end

    it "ignores travel-day items" do
      event.update_columns(google_travel_event_id: "g-travel")

      incoming.apply([ google_item(id: "g-travel", summary: "Edited travel"), google_item(id: "g-x", usan: { "usan_kind" => "travel" }) ])

      expect(ExternalCalendarEvent.count).to eq(0)
      expect(event.reload.google_travel_event_id).to eq("g-travel")
    end

    it "relinks an app-tagged item whose event lost its link instead of importing a duplicate" do
      unlinked = create(:event, account: account)

      incoming.apply([ google_item(id: "g-relink", usan: { "usan_kind" => "event", "usan_event_id" => unlinked.id.to_s }) ])

      expect(unlinked.reload.google_event_id).to eq("g-relink")
      expect(ExternalCalendarEvent.count).to eq(0)
    end
  end
end
