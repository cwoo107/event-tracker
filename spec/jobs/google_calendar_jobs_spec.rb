require "rails_helper"

RSpec.describe "Google Calendar jobs" do
  let(:connection) { create(:google_calendar_connection) }
  let(:account) { connection.account }
  let(:client) { instance_double(GoogleCalendar::Client) }

  before { allow(GoogleCalendar::Client).to receive(:new).and_return(client) }

  describe GoogleCalendarPushJob do
    it "publishes the event through EventPublisher" do
      event = create(:event, account: account)
      allow(client).to receive(:insert_event).and_return(Google::Apis::CalendarV3::Event.new(id: "g-1"))

      described_class.perform_now(event.id)

      expect(event.reload.google_event_id).to eq("g-1")
    end

    it "is a no-op for a missing event or an account that isn't syncing" do
      event = create(:event)

      expect { described_class.perform_now(event.id) }.not_to raise_error
      expect { described_class.perform_now(0) }.not_to raise_error
      expect(GoogleCalendar::Client).not_to have_received(:new)
    end

    it "retries transient errors" do
      event = create(:event, account: account)
      allow(client).to receive(:insert_event).and_raise(GoogleCalendar::TransientError, "slow down")

      expect { described_class.perform_now(event.id) }.to have_enqueued_job(described_class).with(event.id)
    end

    it "discards when access was revoked" do
      event = create(:event, account: account)
      allow(client).to receive(:insert_event).and_raise(GoogleCalendar::AuthorizationRevoked)

      expect { described_class.perform_now(event.id) }.not_to have_enqueued_job(described_class)
    end

    it "records the error on the connection once retries run out" do
      event = create(:event, account: account)
      allow(client).to receive(:insert_event).and_raise(GoogleCalendar::Error, "Forbidden")
      job = described_class.new(event.id)
      job.exception_executions = { "[GoogleCalendar::Error]" => 2 }

      job.perform_now

      expect(connection.reload.last_sync_error).to eq("Forbidden")
    end
  end

  describe GoogleCalendarRemovalJob do
    it "deletes each Google event" do
      allow(client).to receive(:delete_event).and_return(true)

      described_class.perform_now(account.id, %w[g-1 g-2])

      expect(client).to have_received(:delete_event).with("g-1")
      expect(client).to have_received(:delete_event).with("g-2")
    end
  end

  describe GoogleCalendarPullJob do
    it "runs a pull for the connection" do
      allow(client).to receive(:list_events).and_return(google_page([ google_item(id: "g-1") ], next_sync_token: "tok"))

      described_class.perform_now(connection.id)

      expect(account.external_calendar_events.pluck(:google_event_id)).to eq([ "g-1" ])
      expect(connection.reload.sync_token).to eq("tok")
    end

    it "skips connections that need a reconnect" do
      connection.mark_needs_reconnect!

      described_class.perform_now(connection.id)

      expect(GoogleCalendar::Client).not_to have_received(:new)
    end
  end

  describe GoogleCalendarPollJob do
    it "fans out one pull per syncable connection" do
      paused = create(:google_calendar_connection, calendar_id: nil)

      expect { described_class.perform_now }
        .to have_enqueued_job(GoogleCalendarPullJob).with(connection.id).exactly(:once)
      expect(GoogleCalendarPullJob).not_to have_been_enqueued.with(paused.id)
    end
  end

  describe GoogleCalendarBackfillJob do
    it "queues a push for each event in the sync window" do
      event = create(:event, account: account)
      ActiveJob::Base.queue_adapter.enqueued_jobs.clear

      expect { described_class.perform_now(connection.id) }.to have_enqueued_job(GoogleCalendarPushJob).with(event.id).exactly(:once)
    end
  end
end
