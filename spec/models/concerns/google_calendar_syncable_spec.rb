require "rails_helper"

RSpec.describe GoogleCalendarSyncable do
  let(:account) { create(:account) }

  context "without a Google Calendar connection" do
    it "never queues anything" do
      event = nil
      expect { event = create(:event, account: account) }.not_to have_enqueued_job(GoogleCalendarPushJob)
      expect { event.update!(title: "Renamed") }.not_to have_enqueued_job(GoogleCalendarPushJob)
    end
  end

  context "with a connection that hasn't chosen a calendar" do
    before { create(:google_calendar_connection, account: account, calendar_id: nil) }

    it "never queues anything" do
      expect { create(:event, account: account) }.not_to have_enqueued_job(GoogleCalendarPushJob)
    end
  end

  context "with a syncable connection" do
    before { create(:google_calendar_connection, account: account) }

    let!(:event) { create(:event, account: account) }

    it "queues a push on create" do
      expect { create(:event, account: account) }.to have_enqueued_job(GoogleCalendarPushJob)
    end

    it "queues a push when something shown in Google changes" do
      expect { event.update!(title: "Renamed") }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id)
      expect { event.update!(general_notes: "Lot B") }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id)
      expect { event.update!(status: :cancelled) }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id)
      expect { event.update!(overnight_approved: true, travel_date: event.starts_at.to_date - 1) }
        .to have_enqueued_job(GoogleCalendarPushJob).with(event.id)
    end

    it "doesn't queue for changes Google doesn't show" do
      expect { event.update!(prep_minutes: 45) }.not_to have_enqueued_job(GoogleCalendarPushJob)
    end

    it "queues a push when hosts change" do
      admin = create(:user, :admin, account: account)
      liaison = create(:liaison, account: account)

      expect { event.assign_to!(liaison, by: admin) }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id).at_least(:once)
      expect { event.unassign!(by: admin) }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id).at_least(:once)
    end

    it "doesn't queue for edits applied from Google" do
      expect { event.without_google_calendar_push { event.update!(title: "From Google") } }
        .not_to have_enqueued_job(GoogleCalendarPushJob)
    end

    it "queues removal of its Google events when destroyed" do
      event.update_columns(google_event_id: "g-1", google_travel_event_id: "g-2")

      expect { event.destroy! }.to have_enqueued_job(GoogleCalendarRemovalJob).with(account.id, %w[g-1 g-2])
    end

    it "queues nothing on destroy when it was never in Google" do
      expect { event.destroy! }.not_to have_enqueued_job(GoogleCalendarRemovalJob)
    end
  end

  describe "#adopt_external_calendar_event!" do
    before { create(:google_calendar_connection, account: account) }

    it "takes over the Google event, drops the imported row, and pushes the app's details" do
      event = create(:event, account: account)
      external = create(:external_calendar_event, account: account, google_event_id: "g-ext")

      expect { event.adopt_external_calendar_event!(external) }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id)

      expect(event.reload.google_event_id).to eq("g-ext")
      expect(ExternalCalendarEvent.exists?(external.id)).to be(false)
    end

    it "refuses another account's Google event" do
      event = create(:event, account: account)
      external = create(:external_calendar_event)

      expect { event.adopt_external_calendar_event!(external) }.to raise_error(ArgumentError)
    end
  end
end
