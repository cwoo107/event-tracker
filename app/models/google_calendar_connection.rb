# An account's link to one Google Calendar, used to push events out and
# pull externally-created events in (see ExternalCalendarEvent). Holds the
# OAuth tokens and the incremental sync cursor; the sync itself lives in
# the GoogleCalendar namespace (EventPublisher, Pull).
#
# Lifecycle: connect! (OAuth callback) -> choose_calendar! (starts syncing)
# -> syncable? until disconnect!, or until Google revokes access, which
# marks it needs_reconnect? and pauses syncing until connect! again.
class GoogleCalendarConnection < ApplicationRecord
  NEEDS_RECONNECT_MESSAGE = "Google access was revoked or has expired. Reconnect to resume syncing.".freeze

  belongs_to :account
  belongs_to :connected_by, class_name: "User", optional: true

  # Keys come from ENV or are derived from secret_key_base - see
  # config/initializers/active_record_encryption.rb.
  encrypts :refresh_token, :access_token

  validates :account_id, uniqueness: true
  validates :refresh_token, presence: true

  scope :syncable, -> do
    where.not(calendar_id: [ nil, "" ]).where("last_sync_error IS DISTINCT FROM ?", NEEDS_RECONNECT_MESSAGE)
  end

  def syncable?
    calendar_id.present? && !needs_reconnect?
  end

  def needs_reconnect?
    last_sync_error == NEEDS_RECONNECT_MESSAGE
  end

  # :needs_reconnect, :error, :syncing, or :choose_calendar.
  def sync_status
    if needs_reconnect? then :needs_reconnect
    elsif last_sync_error.present? then :error
    elsif syncable? then :syncing
    else :choose_calendar
    end
  end

  def client
    GoogleCalendar::Client.new(self)
  end

  # Stores freshly granted tokens (first connect, or a reconnect after a
  # revoke) and which Google user granted them. A different Google user
  # than before means the chosen calendar and every sync link are stale.
  def connect!(tokens, by:)
    previous_email = google_email
    update!(access_token: tokens.access_token, refresh_token: tokens.refresh_token.presence || refresh_token,
            access_token_expires_at: tokens.expires_at, connected_by: by, last_sync_error: nil)

    # The primary calendar's id is the Google account's email address.
    email = client.calendars.find(&:primary?)&.id
    if previous_email.present? && email != previous_email
      reset_sync_state!
      self.calendar_id = self.calendar_name = nil
    end
    update!(google_email: email)
  end

  # calendar is a GoogleCalendar::Client::CalendarOption. Switching
  # calendars starts over: the old calendar's imported events and links
  # are dropped, then a full pull plus a push of every app event in the
  # sync window are queued.
  def choose_calendar!(calendar)
    changed = calendar.id != calendar_id
    transaction do
      reset_sync_state! if changed
      update!(calendar_id: calendar.id, calendar_name: calendar.name)
    end
    return unless changed

    GoogleCalendarPullJob.perform_later(id)
    GoogleCalendarBackfillJob.perform_later(id)
  end

  # App events a freshly chosen calendar should receive.
  def events_to_backfill
    account.events.where.not(status: :cancelled)
           .where(starts_at: GoogleCalendar::Pull::FULL_SYNC_PAST.ago..)
  end

  # Unlinks everything and forgets the tokens. Leaves the app's own events
  # in Google as they are - they're just no longer kept in sync.
  def disconnect!
    GoogleCalendar::Authorization.new.revoke(refresh_token)
    transaction do
      reset_sync_state!
      destroy!
    end
  end

  def record_sync!(sync_token:)
    update!(sync_token: sync_token, last_synced_at: Time.current, last_sync_error: nil)
  end

  # Never overwrites the reconnect flag with a lesser error.
  def record_sync_error!(message)
    return if needs_reconnect?

    update_columns(last_sync_error: message.to_s.truncate(255), updated_at: Time.current)
  end

  def mark_needs_reconnect!
    update_columns(last_sync_error: NEEDS_RECONNECT_MESSAGE, access_token: nil, access_token_expires_at: nil,
                   updated_at: Time.current)
  end

  private

  def reset_sync_state!
    self.sync_token = nil
    account.external_calendar_events.delete_all
    account.events.where.not(google_event_id: nil).or(account.events.where.not(google_travel_event_id: nil))
           .update_all(google_event_id: nil, google_travel_event_id: nil, google_synced_at: nil)
  end
end
