class CalendarMonth
  # Not an event: the day an overnight event's host travels out
  # (Event#travel_day?), on travel_date. Opens the event it belongs to.
  TravelDayEntry = Data.define(:event) do
    def dates
      [ event.travel_date ]
    end

    def all_day?
      true
    end

    def starts_at
      event.travel_date.in_time_zone
    end

    def ends_at
      starts_at.end_of_day
    end

    def title
      event.travel_day_title
    end

    def sort_key
      [ 0, starts_at.to_i, 1, event.id ]
    end

    def to_partial_path
      "calendar/travel_day_entry"
    end
  end
end
