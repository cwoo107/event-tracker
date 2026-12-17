# Two-way sync between an account's events and one Google Calendar (see
# GoogleCalendarConnection). The pieces:
#
# - GoogleCalendar::Authorization - OAuth 2 consent URL, code exchange,
#   token refresh/revoke.
# - GoogleCalendar::Client - the only thing that talks to the Calendar API
#   (and the seam specs stub).
# - GoogleCalendar::EventPayload - what an app Event (or its travel day)
#   looks like in Google.
# - GoogleCalendar::EventPublisher - app -> Google (upsert/delete).
# - GoogleCalendar::Pull / GoogleCalendar::IncomingItems - Google -> app.
module GoogleCalendar
  class Error < StandardError; end

  # The refresh token no longer works (revoked by the user, expired, or the
  # OAuth client changed) - only reconnecting fixes it, so retrying is
  # pointless.
  class AuthorizationRevoked < Error; end

  # Rate limits, 5xx, timeouts - safe to retry with backoff.
  class TransientError < Error; end

  # events.list answered 410 GONE for our syncToken - do a full resync.
  class SyncTokenExpired < Error; end

  class NotFound < Error; end

  # The app stores event times as wall-clock values in Time.zone (UTC by
  # default, with no per-event zone), so "10:00" on the form means 10:00
  # where the event happens. Google needs real instants, so outbound times
  # are reinterpreted as wall-clock in this zone and inbound ones are
  # converted back. Override with GOOGLE_CALENDAR_TIME_ZONE (any Rails
  # zone name, e.g. "Mountain Time (US & Canada)").
  DEFAULT_TIME_ZONE = "Pacific Time (US & Canada)".freeze

  def self.configured?
    AppCredentials.google_client_id.present? && AppCredentials.google_client_secret.present?
  end

  def self.time_zone
    ActiveSupport::TimeZone[ENV["GOOGLE_CALENDAR_TIME_ZONE"].presence || DEFAULT_TIME_ZONE] ||
      ActiveSupport::TimeZone[DEFAULT_TIME_ZONE]
  end

  # App wall-clock time -> the same wall-clock time in the calendar's zone.
  def self.to_google_time(time)
    time_zone.local(time.year, time.month, time.day, time.hour, time.min, time.sec).to_datetime
  end

  # A real instant from Google -> the app's wall-clock representation.
  def self.from_google_time(time)
    local = time.in_time_zone(time_zone)
    Time.zone.local(local.year, local.month, local.day, local.hour, local.min, local.sec)
  end
end
