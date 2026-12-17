# Keeps an Event mirrored on its account's Google Calendar: any committed
# create, or update to something that shows up on the Google side, queues
# GoogleCalendarPushJob; destroying it queues GoogleCalendarRemovalJob.
# Host changes queue a push from Assignment.
#
# Only queues when the account has a syncable GoogleCalendarConnection, so
# accounts without one (and every spec that doesn't create one) never
# enqueue anything. Edits applied FROM Google run inside
# #without_google_calendar_push, so they never bounce straight back.
module GoogleCalendarSyncable
  extend ActiveSupport::Concern

  # Columns that change what the Google event (or travel day) shows.
  GOOGLE_CALENDAR_ATTRIBUTES = %w[
    title starts_at ends_at status venue_name address city state zip general_notes
    estimated_attendees audience event_type_id overnight_approved travel_date google_event_id
  ].freeze

  included do
    after_save :flag_google_calendar_push
    after_commit :push_to_google_calendar_later, on: %i[create update]
    after_commit :remove_from_google_calendar_later, on: :destroy
  end

  def without_google_calendar_push
    @google_calendar_push_suppressed = true
    yield
  ensure
    @google_calendar_push_suppressed = false
  end

  def queue_google_calendar_push
    GoogleCalendarPushJob.perform_later(id) if google_calendar_syncing?
  end

  # Completes converting a Google-originated event: this (saved) Event
  # takes over the Google event, the ExternalCalendarEvent row goes, and
  # the resulting push rewrites the Google event with this event's details
  # - one event in Google, not a duplicate.
  def adopt_external_calendar_event!(external)
    raise ArgumentError, "external calendar event belongs to another account" unless external.account_id == account_id

    transaction do
      update!(google_event_id: external.google_event_id)
      external.destroy!
    end
  end

  private

  def flag_google_calendar_push
    return if @google_calendar_push_suppressed

    @google_calendar_push_pending = true if previously_new_record? || saved_changes.keys.intersect?(GOOGLE_CALENDAR_ATTRIBUTES)
  end

  def push_to_google_calendar_later
    return unless @google_calendar_push_pending

    @google_calendar_push_pending = false
    queue_google_calendar_push
  end

  def remove_from_google_calendar_later
    google_ids = [ google_event_id, google_travel_event_id ].compact
    return if google_ids.empty? || !google_calendar_syncing?

    GoogleCalendarRemovalJob.perform_later(account_id, google_ids)
  end

  def google_calendar_syncing?
    !!account&.google_calendar_connection&.syncable?
  end
end
