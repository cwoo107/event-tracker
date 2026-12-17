require "google/apis/calendar_v3"

# What an app Event looks like on Google Calendar: either the event itself
# (kind :event) or its all-day travel day (kind :travel, see
# Event#travel_day?). The private extended properties mark it as ours, so
# GoogleCalendar::IncomingItems never imports it back as an
# ExternalCalendarEvent.
module GoogleCalendar
  class EventPayload
    KINDS = %i[event travel].freeze

    def initialize(event, kind: :event)
      raise ArgumentError, "unknown kind #{kind.inspect}" unless KINDS.include?(kind)

      @event = event
      @kind = kind
    end

    def to_google
      Google::Apis::CalendarV3::Event.new(
        summary: summary,
        description: description,
        location: (location if @kind == :event),
        start: start_time,
        end: end_time,
        status: "confirmed",
        extended_properties: Google::Apis::CalendarV3::Event::ExtendedProperties.new(
          private: { "usan_event_id" => @event.id.to_s, "usan_kind" => @kind.to_s }
        )
      )
    end

    def summary
      @kind == :travel ? @event.travel_day_title : @event.title
    end

    def location
      street = [ @event.address, @event.city, [ @event.state, @event.zip ].compact_blank.join(" ") ].compact_blank
      [ @event.venue_name, *street ].compact_blank.uniq.join(", ").presence
    end

    def description
      lines = @kind == :travel ? travel_lines : event_lines
      lines << "View in USAN Events: #{event_url}" if event_url
      lines.compact.join("\n")
    end

    private

    def event_lines
      lines = []
      lines << "Type: #{@event.event_type.name}" if @event.event_type
      lines << "Status: #{@event.status.humanize}"
      lines << "Hosts: #{hosts_text}"
      lines << "Attendance: #{@event.estimated_attendees}" if @event.estimated_attendees.present?
      lines << "Audience: #{@event.audience}" if @event.audience.present?
      lines << "Travel day: #{@event.travel_date.strftime('%a, %b %-d')}" if @event.travel_day?
      lines.push("", "Notes:", @event.general_notes.strip) if @event.general_notes.present?
      lines << ""
    end

    def travel_lines
      [ "Travel day for #{@event.title} on #{@event.starts_at.strftime('%a, %b %-d')}.",
       "Hosts: #{hosts_text}", "" ]
    end

    def hosts_text
      hosts = @event.active_assignments.sort_by { |a| [ a.role_primary? ? 0 : 1, a.created_at.to_i ] }.map do |assignment|
        assignment.role_primary? ? "#{assignment.host_name} (primary)" : assignment.host_name
      end
      hosts.any? ? hosts.join(", ") : "Unassigned"
    end

    def start_time
      return all_day(@event.travel_date) if @kind == :travel

      timed(@event.starts_at)
    end

    # All-day end dates are exclusive in Google.
    def end_time
      return all_day(@event.travel_date + 1.day) if @kind == :travel

      timed(@event.ends_at)
    end

    def timed(time)
      Google::Apis::CalendarV3::EventDateTime.new(
        date_time: GoogleCalendar.to_google_time(time), time_zone: GoogleCalendar.time_zone.tzinfo.name
      )
    end

    def all_day(date)
      Google::Apis::CalendarV3::EventDateTime.new(date: date)
    end

    def event_url
      host = AppCredentials.app_host
      return if host.blank?

      protocol = host.start_with?("localhost", "127.0.0.1") ? "http" : "https"
      Rails.application.routes.url_helpers.event_url(@event, host: host.delete_prefix("https://").delete_prefix("http://"), protocol: protocol)
    end
  end
end
