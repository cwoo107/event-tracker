# An event that originated in the account's Google Calendar (not created
# in this app), shown on the app calendar in a different color. Kept in
# step with Google by GoogleCalendar::Pull; never pushed back.
#
# Converting one into an app Event is two steps: #to_event_attributes
# prefills the new-event form, then Event#adopt_external_calendar_event!
# links the saved Event to this Google event (and destroys this row), so
# Google ends up with one event, not two.
class ExternalCalendarEvent < ApplicationRecord
  # Google Calendar's default blue - how Google-originated items are told
  # apart from app events (which use host/status colors).
  COLOR = "#4285f4".freeze
  SOURCE_LABEL = "Google Calendar".freeze

  # Prefill for an all-day item, which has no times an Event could use.
  ALL_DAY_DEFAULT_HOURS = (9..17)

  belongs_to :account

  validates :google_event_id, presence: true, uniqueness: { scope: :account_id }

  scope :overlapping, ->(range) { where("starts_at <= ? AND ends_at >= ?", range.end, range.begin) }
  scope :chronological, -> { order(:starts_at) }

  def color
    COLOR
  end

  # Attributes for a new (unsaved) Event, for the new-event form. Google
  # locations are free text with no coordinates, so only the address text
  # is prefilled - the form's location picker geocodes it.
  def to_event_attributes
    {
      title: title,
      starts_at: event_starts_at,
      ends_at: event_ends_at,
      venue_name: venue_and_address.first,
      address: venue_and_address.last,
      general_notes: description.presence
    }.compact
  end

  private

  def event_starts_at
    all_day? ? starts_at.change(hour: ALL_DAY_DEFAULT_HOURS.begin) : starts_at
  end

  def event_ends_at
    all_day? ? starts_at.change(hour: ALL_DAY_DEFAULT_HOURS.end) : ends_at
  end

  # "Community Center, 123 Main St, Sacramento, CA" -> venue "Community
  # Center", address "123 Main St, Sacramento, CA". A location that starts
  # with a street number is all address.
  def venue_and_address
    @venue_and_address ||= begin
      parts = location.to_s.split(",").map(&:strip).compact_blank
      if parts.size > 1 && !parts.first.match?(/\A\d/)
        [ parts.first, parts.drop(1).join(", ") ]
      else
        [ nil, parts.join(", ").presence ]
      end
    end
  end
end
