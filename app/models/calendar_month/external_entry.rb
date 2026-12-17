class CalendarMonth
  # An item made in the account's Google Calendar (ExternalCalendarEvent),
  # on every day it spans. All-day rows run from 00:00 on the first day to
  # the end of the last; a timed item ending exactly at midnight doesn't
  # spill onto the next day.
  ExternalEntry = Data.define(:external_event) do
    def dates
      first = starts_at.to_date
      last_moment = ends_at > starts_at && ends_at == ends_at.beginning_of_day ? ends_at - 1.second : ends_at
      (first..[ last_moment.to_date, first ].max).to_a
    end

    def all_day?
      external_event.all_day?
    end

    def starts_at
      external_event.starts_at
    end

    def ends_at
      external_event.ends_at
    end

    def title
      external_event.title.presence || "(No title)"
    end

    def sort_key
      [ all_day? ? 0 : 1, starts_at.to_i, 2, external_event.id ]
    end

    def to_partial_path
      "calendar/external_entry"
    end
  end
end
