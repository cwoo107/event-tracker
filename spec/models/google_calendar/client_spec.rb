require "rails_helper"

RSpec.describe GoogleCalendar::Client do
  let(:connection) { create(:google_calendar_connection, calendar_id: "team@group.calendar.google.com") }
  let(:service) { instance_double(Google::Apis::CalendarV3::CalendarService, "authorization=": nil) }
  let(:authorization) { instance_double(GoogleCalendar::Authorization) }
  let(:client) { described_class.new(connection, service: service, authorization: authorization) }

  def calendar_entry(id, summary, access_role: "owner", primary: nil)
    Google::Apis::CalendarV3::CalendarListEntry.new(id: id, summary: summary, access_role: access_role, primary: primary)
  end

  def client_error(status, body = "")
    Google::Apis::ClientError.new("boom", status_code: status, body: body)
  end

  describe "#calendars" do
    it "lists writable calendars, primary first, across pages" do
      allow(service).to receive(:list_calendar_lists).with(min_access_role: "writer", page_token: nil).and_return(
        Google::Apis::CalendarV3::CalendarList.new(items: [ calendar_entry("b", "Zoo"), calendar_entry("r", "Holidays", access_role: "reader") ], next_page_token: "p2")
      )
      allow(service).to receive(:list_calendar_lists).with(min_access_role: "writer", page_token: "p2").and_return(
        Google::Apis::CalendarV3::CalendarList.new(items: [ calendar_entry("me@example.com", "Me", primary: true), calendar_entry("a", "Events", access_role: "writer") ])
      )

      expect(client.calendars.map(&:id)).to eq(%w[me@example.com a b])
      expect(client.calendars.first).to be_primary
    end
  end

  describe "#list_events" do
    it "requests expanded instances from the chosen calendar with the sync token" do
      page = google_page([])
      expect(service).to receive(:list_events).with(
        "team@group.calendar.google.com", hash_including(sync_token: "tok", single_events: true, show_deleted: true, time_min: nil)
      ).and_return(page)

      expect(client.list_events(sync_token: "tok")).to eq(page)
    end

    it "raises SyncTokenExpired on 410 fullSyncRequired" do
      allow(service).to receive(:list_events).and_raise(client_error(410, '{"error":{"errors":[{"reason":"fullSyncRequired"}]}}'))

      expect { client.list_events(sync_token: "old") }.to raise_error(GoogleCalendar::SyncTokenExpired)
    end
  end

  describe "error translation" do
    it "turns rate limits and server errors into TransientError" do
      allow(service).to receive(:insert_event).and_raise(Google::Apis::RateLimitError.new("slow down"))
      expect { client.insert_event(Google::Apis::CalendarV3::Event.new) }.to raise_error(GoogleCalendar::TransientError)

      allow(service).to receive(:insert_event).and_raise(client_error(403, '{"reason":"userRateLimitExceeded"}'))
      expect { client.insert_event(Google::Apis::CalendarV3::Event.new) }.to raise_error(GoogleCalendar::TransientError)

      allow(service).to receive(:insert_event).and_raise(Google::Apis::ServerError.new("down"))
      expect { client.insert_event(Google::Apis::CalendarV3::Event.new) }.to raise_error(GoogleCalendar::TransientError)
    end

    it "turns 404 into NotFound" do
      allow(service).to receive(:update_event).and_raise(client_error(404))

      expect { client.update_event("gone", Google::Apis::CalendarV3::Event.new) }.to raise_error(GoogleCalendar::NotFound)
    end

    it "treats deleting an already-deleted event as done" do
      allow(service).to receive(:delete_event).and_raise(client_error(410, '{"reason":"deleted"}'))

      expect(client.delete_event("gone")).to be(true)
    end
  end

  describe "access tokens" do
    it "uses a still-fresh access token as is" do
      allow(service).to receive(:delete_event)
      client.delete_event("x")

      expect(service).to have_received(:authorization=).with("test-access-token")
    end

    it "refreshes and persists an expiring token before calling" do
      connection.update!(access_token_expires_at: 30.seconds.from_now)
      allow(authorization).to receive(:refresh).with("test-refresh-token").and_return(
        GoogleCalendar::Authorization::Tokens.new(access_token: "new-access", refresh_token: "test-refresh-token", expires_at: 1.hour.from_now)
      )
      allow(service).to receive(:delete_event)

      client.delete_event("x")

      expect(service).to have_received(:authorization=).with("new-access")
      expect(connection.reload.access_token).to eq("new-access")
    end

    it "refreshes once after a 401 and retries" do
      allow(authorization).to receive(:refresh).and_return(
        GoogleCalendar::Authorization::Tokens.new(access_token: "new-access", refresh_token: "test-refresh-token", expires_at: 1.hour.from_now)
      )
      calls = 0
      allow(service).to receive(:delete_event) do
        calls += 1
        raise Google::Apis::AuthorizationError, "expired" if calls == 1
      end

      expect(client.delete_event("x")).to be(true)
      expect(calls).to eq(2)
    end

    it "marks the connection as needing a reconnect when the refresh token is revoked" do
      connection.update!(access_token_expires_at: 1.minute.ago)
      allow(authorization).to receive(:refresh).and_raise(GoogleCalendar::AuthorizationRevoked, "invalid_grant")

      expect { client.delete_event("x") }.to raise_error(GoogleCalendar::AuthorizationRevoked)
      expect(connection.reload).to be_needs_reconnect
      expect(connection).not_to be_syncable
    end
  end
end
