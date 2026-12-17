# Google -> app: applies one page of Google Calendar items to an account.
#
# - An item that IS an app Event (matches events.google_event_id): Google
#   edits to its title/times are copied back, only when they actually
#   differ and without queuing a push back to Google (no ping-pong); moved
#   times recompute drive legs just as an edit in the app does.
#   Deleted/cancelled in Google just unlinks it - Google never deletes or
#   cancels an app event.
# - A travel-day item the app pushed: ignored (the app owns it).
# - Any other item the app pushed (tagged via extended properties) whose
#   event lost its link: relinked rather than imported as a duplicate.
# - Everything else is an ExternalCalendarEvent: upserted, or removed when
#   deleted/cancelled in Google.
#
# Returns the Google ids it saw, so a full sync can prune what's gone.
module GoogleCalendar
  class IncomingItems
    def initialize(account)
      @account = account
    end

    def apply(items)
      items = Array(items)
      ids = items.map(&:id)
      @events = @account.events.where(google_event_id: ids).index_by(&:google_event_id)
      @travel_ids = @account.events.where(google_travel_event_id: ids).pluck(:google_travel_event_id).to_set
      @externals = @account.external_calendar_events.where(google_event_id: ids).index_by(&:google_event_id)

      items.each { |item| apply_item(item) }
      ids
    end

    private

    def apply_item(item)
      kind = private_property(item, "usan_kind")
      return if kind == "travel" || @travel_ids.include?(item.id)

      if (event = @events[item.id])
        cancelled?(item) ? event.update_columns(google_event_id: nil) : copy_changes_to(event, item)
      elsif kind == "event"
        relink(item)
      elsif cancelled?(item)
        @externals[item.id]&.destroy!
      else
        upsert_external(item)
      end
    end

    def copy_changes_to(event, item)
      changes = {}
      changes[:title] = item.summary if item.summary.present? && item.summary != event.title
      times_for(item).each { |attr, value| changes[attr] = value if event.public_send(attr).to_i != value.to_i }
      return if changes.empty?

      saved = event.without_google_calendar_push { event.update(changes) }
      if saved
        event.refresh_drive_times_later if event.saved_change_to_drive_inputs?
      else
        Rails.logger.warn("GoogleCalendar: couldn't apply Google edits to event #{event.id}: #{event.errors.full_messages.to_sentence}")
      end
    end

    # Timed items only - an app event turned all-day in Google keeps its
    # times rather than collapsing to midnight.
    def times_for(item)
      return {} unless item.start&.date_time && item.end&.date_time

      { starts_at: GoogleCalendar.from_google_time(item.start.date_time),
        ends_at: GoogleCalendar.from_google_time(item.end.date_time) }
    end

    def relink(item)
      return if cancelled?(item)

      event = @account.events.find_by(id: private_property(item, "usan_event_id"), google_event_id: nil)
      event&.update_columns(google_event_id: item.id)
    end

    def upsert_external(item)
      external = @externals[item.id] || @account.external_calendar_events.new(google_event_id: item.id)
      external.update!(
        title: item.summary.presence || "(No title)",
        description: item.description,
        location: item.location,
        html_link: item.html_link,
        status: item.status,
        **external_times(item)
      )
    end

    # All-day items run from the start of their first day to the end of
    # their last (Google's end date is exclusive), so they don't spill
    # onto the following day in ExternalCalendarEvent.overlapping.
    def external_times(item)
      if item.start&.date_time
        { all_day: false, starts_at: GoogleCalendar.from_google_time(item.start.date_time),
          ends_at: GoogleCalendar.from_google_time(item.end&.date_time || item.start.date_time) }
      else
        first_day = Date.parse(item.start.date.to_s)
        last_day = item.end&.date ? Date.parse(item.end.date.to_s) - 1.day : first_day
        { all_day: true, starts_at: Time.zone.local(first_day.year, first_day.month, first_day.day),
          ends_at: Time.zone.local(last_day.year, last_day.month, last_day.day).end_of_day }
      end
    end

    def cancelled?(item)
      item.status == "cancelled"
    end

    def private_property(item, key)
      item.extended_properties&.private&.[](key)
    end
  end
end
