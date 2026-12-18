require "rails_helper"

RSpec.describe "Google Calendar connection", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:client) { instance_double(GoogleCalendar::Client) }
  let(:authorization) { instance_double(GoogleCalendar::Authorization) }
  let(:calendars) do
    [ GoogleCalendar::Client::CalendarOption.new(id: "me@example.com", name: "Me", primary: true),
     GoogleCalendar::Client::CalendarOption.new(id: "team-cal", name: "Team events", primary: false) ]
  end

  before do
    allow(AppCredentials).to receive_messages(google_client_id: "client-123", google_client_secret: "shh")
    allow(GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:calendars).and_return(calendars)
  end

  def start_oauth
    get new_google_calendar_connection_path
    Rack::Utils.parse_query(URI.parse(response.location).query)["state"]
  end

  describe "settings card" do
    before { sign_in_as(admin) }

    it "offers to connect" do
      get account_users_path

      expect(response.body).to include("Google Calendar", "Connect Google Calendar")
    end

    it "explains instead of offering a broken button when Google isn't configured" do
      allow(AppCredentials).to receive(:google_client_id).and_return(nil)

      get account_users_path

      expect(response.body).to include("isn't set up for this app yet")
      expect(response.body).not_to include("Connect Google Calendar")
    end

    it "shows who's connected, the sync state, and the calendar chooser frame" do
      create(:google_calendar_connection, account: account, google_email: "me@example.com",
                                          calendar_name: "Team events", last_synced_at: 3.minutes.ago)

      get account_users_path

      expect(response.body).to include("me@example.com", "Syncing with Team events", "Last synced 3 minutes ago",
                                       "Sync now", "Disconnect", calendars_google_calendar_connection_path)
    end

    it "lists writable calendars in the lazy frame" do
      create(:google_calendar_connection, account: account, calendar_id: "team-cal")

      get calendars_google_calendar_connection_path

      expect(response.body).to include("google_calendar_choices", "Me (primary)", "Team events", "Switch calendar")
    end

    context "in the app" do
      let(:native) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

      # Google's redirect back would land in an in-app browser without the
      # app's session, so the round trip can't complete there.
      it "points to the web for connecting instead of starting an OAuth flow that can't finish" do
        get account_users_path, headers: native

        expect(response.body).to include("on a computer to connect Google Calendar")
        expect(response.body).not_to include(new_google_calendar_connection_path)
      end

      it "still manages an existing connection, pointing to the web only to reconnect" do
        create(:google_calendar_connection, account: account).mark_needs_reconnect!

        get account_users_path, headers: native

        expect(response.body).to include("on a computer to reconnect", "Disconnect")
        expect(response.body).not_to include(new_google_calendar_connection_path)
      end
    end

    it "asks for a reconnect when access was revoked" do
      create(:google_calendar_connection, account: account).mark_needs_reconnect!

      get account_users_path

      expect(response.body).to include("Reconnect needed", "Reconnect")
    end
  end

  describe "connecting" do
    before { sign_in_as(admin) }

    it "redirects to Google with a state param" do
      get new_google_calendar_connection_path

      expect(response.location).to start_with("https://accounts.google.com/o/oauth2/auth")
      query = Rack::Utils.parse_query(URI.parse(response.location).query)
      expect(query).to include("redirect_uri" => google_calendar_callback_url, "access_type" => "offline")
      expect(query["state"]).to be_present
    end

    it "stores the tokens on a valid callback" do
      state = start_oauth
      allow(GoogleCalendar::Authorization).to receive(:new).and_return(authorization)
      allow(authorization).to receive(:exchange_code).with("the-code").and_return(
        GoogleCalendar::Authorization::Tokens.new(access_token: "a", refresh_token: "r", expires_at: 1.hour.from_now)
      )

      get google_calendar_callback_path, params: { state: state, code: "the-code" }

      connection = account.reload.google_calendar_connection
      expect(connection).to have_attributes(google_email: "me@example.com", refresh_token: "r", connected_by: admin)
      expect(response).to redirect_to(account_users_path(anchor: "google-calendar"))
    end

    it "rejects a callback whose state doesn't match" do
      start_oauth
      allow(GoogleCalendar::Authorization).to receive(:new).and_return(authorization)
      allow(authorization).to receive(:exchange_code)

      get google_calendar_callback_path, params: { state: "forged", code: "the-code" }

      expect(authorization).not_to have_received(:exchange_code)
      expect(account.reload.google_calendar_connection).to be_nil
      expect(flash[:alert]).to include("expired")
    end

    it "rejects a callback with no state started in this session" do
      get google_calendar_callback_path, params: { state: "anything", code: "the-code" }

      expect(account.reload.google_calendar_connection).to be_nil
    end

    it "handles the admin declining consent" do
      state = start_oauth

      get google_calendar_callback_path, params: { state: state, error: "access_denied" }

      expect(account.reload.google_calendar_connection).to be_nil
      expect(flash[:alert]).to eq("Google Calendar wasn't connected.")
    end
  end

  describe "managing a connection" do
    let!(:connection) { create(:google_calendar_connection, account: account, calendar_id: nil) }

    before { sign_in_as(admin) }

    it "chooses one of the account's calendars" do
      patch google_calendar_connection_path, params: { calendar_id: "team-cal" }

      expect(connection.reload).to have_attributes(calendar_id: "team-cal", calendar_name: "Team events")
    end

    it "refuses a calendar that isn't in the Google account's list" do
      patch google_calendar_connection_path, params: { calendar_id: "someone-elses" }

      expect(connection.reload.calendar_id).to be_nil
    end

    it "queues a pull on Sync now" do
      connection.update!(calendar_id: "team-cal")

      expect { post sync_google_calendar_connection_path }.to have_enqueued_job(GoogleCalendarPullJob).with(connection.id)
    end

    it "disconnects" do
      allow(GoogleCalendar::Authorization).to receive(:new).and_return(authorization)
      allow(authorization).to receive(:revoke).and_return(true)

      delete google_calendar_connection_path

      expect(account.reload.google_calendar_connection).to be_nil
    end
  end

  describe "access" do
    it "is admin-only" do
      coordinator = create(:user, :coordinator, account: account)
      connection = create(:google_calendar_connection, account: account)
      sign_in_as(coordinator)

      get new_google_calendar_connection_path
      expect(response).to redirect_to(root_path)

      delete google_calendar_connection_path
      expect(connection.reload).to be_persisted
    end

    it "only ever touches the signed-in account's connection" do
      other_connection = create(:google_calendar_connection, calendar_id: "theirs")
      sign_in_as(admin)

      patch google_calendar_connection_path, params: { calendar_id: "team-cal" }
      delete google_calendar_connection_path

      expect(other_connection.reload).to have_attributes(calendar_id: "theirs")
      expect(flash[:alert]).to eq("Google Calendar isn't connected.")
    end

    it "rejects a callback started from a different account" do
      other_account = create(:account)
      create(:account_membership, user: admin, account: other_account, role: :admin)
      sign_in_as(admin)
      state = start_oauth
      post account_switches_path(account_id: other_account.id)
      allow(GoogleCalendar::Authorization).to receive(:new).and_return(authorization)
      allow(authorization).to receive(:exchange_code)

      get google_calendar_callback_path, params: { state: state, code: "the-code" }

      expect(authorization).not_to have_received(:exchange_code)
      expect(other_account.reload.google_calendar_connection).to be_nil
    end

    it "keeps the OAuth code and tokens out of the logs" do
      filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

      filtered = filter.filter("code" => "4/0Ab-code", "state" => "abc", "refresh_token" => "1//rt", "access_token" => "ya29")

      expect(filtered).to eq("code" => "[FILTERED]", "state" => "abc", "refresh_token" => "[FILTERED]", "access_token" => "[FILTERED]")
    end
  end
end
