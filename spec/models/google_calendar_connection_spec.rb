require "rails_helper"

RSpec.describe GoogleCalendarConnection, type: :model do
  subject { create(:google_calendar_connection) }

  it { is_expected.to belong_to(:account) }
  it { is_expected.to belong_to(:connected_by).class_name("User").optional }
  it { is_expected.to validate_uniqueness_of(:account_id) }
  it { is_expected.to validate_presence_of(:refresh_token) }

  it "is destroyed with its account" do
    connection = create(:google_calendar_connection)

    expect { connection.account.destroy! }.to change(GoogleCalendarConnection, :count).by(-1)
  end

  it "encrypts the OAuth tokens at rest" do
    connection = create(:google_calendar_connection, refresh_token: "secret-refresh")

    raw = GoogleCalendarConnection.connection.select_value("SELECT refresh_token FROM google_calendar_connections WHERE id = #{connection.id}")
    expect(raw).not_to include("secret-refresh")
    expect(connection.reload.refresh_token).to eq("secret-refresh")
  end

  describe "sync status" do
    it "is syncable once a calendar is chosen and access is intact" do
      connection = build(:google_calendar_connection, calendar_id: nil)
      expect(connection).not_to be_syncable
      expect(connection.sync_status).to eq(:choose_calendar)

      connection.calendar_id = "primary"
      expect(connection).to be_syncable
      expect(connection.sync_status).to eq(:syncing)
    end

    it "stops syncing once access is revoked" do
      connection = create(:google_calendar_connection)

      connection.mark_needs_reconnect!

      expect(connection).to be_needs_reconnect
      expect(connection.sync_status).to eq(:needs_reconnect)
      expect(GoogleCalendarConnection.syncable).not_to include(connection)
    end

    it "doesn't let a lesser error hide the reconnect flag" do
      connection = create(:google_calendar_connection)
      connection.mark_needs_reconnect!

      connection.record_sync_error!("Rate limit exceeded")

      expect(connection.reload).to be_needs_reconnect
    end

    it "clears the error on a successful sync" do
      connection = create(:google_calendar_connection, last_sync_error: "Boom")

      connection.record_sync!(sync_token: "tok")

      expect(connection).to have_attributes(sync_token: "tok", last_sync_error: nil, sync_status: :syncing)
    end
  end

  describe "#connect!" do
    let(:account) { create(:account) }
    let(:admin) { create(:user, :admin, account: account) }
    let(:client) { instance_double(GoogleCalendar::Client) }
    let(:tokens) { GoogleCalendar::Authorization::Tokens.new(access_token: "a", refresh_token: "r", expires_at: 1.hour.from_now) }

    before do
      allow(GoogleCalendar::Client).to receive(:new).and_return(client)
      allow(client).to receive(:calendars).and_return([ GoogleCalendar::Client::CalendarOption.new(id: "me@example.com", name: "Me", primary: true) ])
    end

    it "stores the tokens and the Google account's email" do
      connection = account.build_google_calendar_connection

      connection.connect!(tokens, by: admin)

      expect(connection.reload).to have_attributes(google_email: "me@example.com", refresh_token: "r", access_token: "a", connected_by: admin)
    end

    it "clears a reconnect flag and keeps the chosen calendar on reconnect as the same Google user" do
      connection = create(:google_calendar_connection, account: account, google_email: "me@example.com", calendar_id: "cal-1")
      connection.mark_needs_reconnect!

      connection.connect!(tokens, by: admin)

      expect(connection.reload).to have_attributes(calendar_id: "cal-1", last_sync_error: nil)
      expect(connection).to be_syncable
    end

    it "starts over when a different Google user connects" do
      connection = create(:google_calendar_connection, account: account, google_email: "someone-else@example.com", calendar_id: "cal-1")
      create(:external_calendar_event, account: account)

      connection.connect!(tokens, by: admin)

      expect(connection.reload.calendar_id).to be_nil
      expect(account.external_calendar_events).to be_empty
    end
  end

  describe "#choose_calendar!" do
    let(:connection) { create(:google_calendar_connection, calendar_id: nil, sync_token: "old") }
    let(:calendar) { GoogleCalendar::Client::CalendarOption.new(id: "team-cal", name: "Team", primary: false) }

    it "resets sync state and queues a full pull plus a backfill" do
      create(:external_calendar_event, account: connection.account)
      event = create(:event, account: connection.account, google_event_id: "g-old")

      expect { connection.choose_calendar!(calendar) }
        .to have_enqueued_job(GoogleCalendarPullJob).with(connection.id)
        .and have_enqueued_job(GoogleCalendarBackfillJob).with(connection.id)

      expect(connection.reload).to have_attributes(calendar_id: "team-cal", calendar_name: "Team", sync_token: nil)
      expect(connection.account.external_calendar_events).to be_empty
      expect(event.reload.google_event_id).to be_nil
    end

    it "does nothing extra when the same calendar is chosen again" do
      connection.update!(calendar_id: "team-cal")

      expect { connection.choose_calendar!(calendar) }.not_to have_enqueued_job(GoogleCalendarPullJob)
      expect(connection.reload.sync_token).to eq("old")
    end
  end

  describe "#disconnect!" do
    it "revokes the token, unlinks events, and removes imported Google events" do
      connection = create(:google_calendar_connection)
      account = connection.account
      event = create(:event, account: account, google_event_id: "g-1", google_travel_event_id: "g-2")
      create(:external_calendar_event, account: account)
      authorization = instance_double(GoogleCalendar::Authorization, revoke: true)
      allow(GoogleCalendar::Authorization).to receive(:new).and_return(authorization)

      connection.disconnect!

      expect(authorization).to have_received(:revoke).with("test-refresh-token")
      expect(account.reload.google_calendar_connection).to be_nil
      expect(account.external_calendar_events).to be_empty
      expect(event.reload).to have_attributes(google_event_id: nil, google_travel_event_id: nil)
    end
  end

  describe "#events_to_backfill" do
    it "includes live events in the sync window" do
      connection = create(:google_calendar_connection)
      upcoming = create(:event, account: connection.account)
      create(:event, account: connection.account, status: :cancelled)
      create(:event, account: connection.account, starts_at: 1.year.ago, ends_at: 1.year.ago + 1.hour)
      create(:event)

      expect(connection.events_to_backfill).to contain_exactly(upcoming)
    end
  end
end
