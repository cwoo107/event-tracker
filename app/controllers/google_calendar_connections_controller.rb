# Admin-only: connecting the account's Google Calendar (OAuth 2), choosing
# which calendar to sync, "Sync now", and disconnecting. Lives on the
# Account settings screen (account_users#index).
#
# OAuth CSRF: #new stores a random state (bound to the current account) in
# the session; #callback only accepts Google's redirect when it echoes that
# same state back for the same account.
class GoogleCalendarConnectionsController < ApplicationController
  STATE_SESSION_KEY = :google_calendar_oauth

  before_action :require_admin!
  before_action :set_connection, only: %i[calendars update sync destroy]

  def new
    unless GoogleCalendar.configured?
      redirect_to google_calendar_settings_path, alert: "Google Calendar isn't set up for this app yet."
      return
    end

    state = SecureRandom.urlsafe_base64(32)
    session[STATE_SESSION_KEY] = { "state" => state, "account_id" => Current.account.id }
    redirect_to authorization.authorization_url(state: state), allow_other_host: true
  end

  # GET /google_calendar/callback - Google's redirect after consent.
  def callback
    expected = session.delete(STATE_SESSION_KEY) || {}

    unless valid_state?(expected)
      redirect_to google_calendar_settings_path, alert: "That Google sign-in link expired or didn't come from here. Try connecting again."
      return
    end

    if params[:error].present? || params[:code].blank?
      redirect_to google_calendar_settings_path, alert: "Google Calendar wasn't connected."
      return
    end

    connection = Current.account.google_calendar_connection || Current.account.build_google_calendar_connection
    connection.connect!(authorization.exchange_code(params[:code]), by: Current.user)
    redirect_to google_calendar_settings_path, notice: "Connected to Google as #{connection.google_email}. Choose a calendar to sync."
  rescue GoogleCalendar::Error => e
    Rails.logger.warn("Google Calendar connect failed for account #{Current.account.id}: #{e.message}")
    redirect_to google_calendar_settings_path, alert: "Google Calendar couldn't be connected. Try again."
  end

  # Lazy turbo frame on the settings screen - kept out of the page render
  # so a slow or failing Google never holds up the whole screen.
  def calendars
    @calendars =
      begin
        @connection.client.calendars
      rescue GoogleCalendar::Error
        nil
      end
  end

  def update
    calendar = @connection.client.calendars.find { |option| option.id == params[:calendar_id] }

    if calendar
      @connection.choose_calendar!(calendar)
      redirect_to google_calendar_settings_path, notice: "Syncing with #{calendar.name}."
    else
      redirect_to google_calendar_settings_path, alert: "Choose one of your Google calendars."
    end
  rescue GoogleCalendar::Error
    redirect_to google_calendar_settings_path, alert: "Couldn't reach Google Calendar. Try again in a minute."
  end

  def sync
    GoogleCalendarPullJob.perform_later(@connection.id) if @connection.syncable?
    redirect_to google_calendar_settings_path, notice: "Sync started. New Google events will appear in a minute or two."
  end

  def destroy
    @connection.disconnect!
    redirect_to google_calendar_settings_path, notice: "Google Calendar disconnected."
  end

  private

  def require_admin!
    return if Current.admin?

    redirect_to root_path, alert: "Only admins can do that."
  end

  def set_connection
    @connection = Current.account.google_calendar_connection
    redirect_to google_calendar_settings_path, alert: "Google Calendar isn't connected." unless @connection
  end

  def valid_state?(expected)
    expected["state"].present? && expected["account_id"] == Current.account.id &&
      ActiveSupport::SecurityUtils.secure_compare(expected["state"], params[:state].to_s)
  end

  def authorization
    GoogleCalendar::Authorization.new(redirect_uri: google_calendar_callback_url)
  end

  # The account settings screen, scrolled to the Google Calendar card.
  def google_calendar_settings_path
    account_users_path(anchor: "google-calendar")
  end
end
