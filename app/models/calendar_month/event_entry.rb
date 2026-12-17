class CalendarMonth
  # An app event on its start date.
  EventEntry = Data.define(:event) do
    def dates
      [ event.starts_at.to_date ]
    end

    def all_day?
      false
    end

    def starts_at
      event.starts_at
    end

    def ends_at
      event.ends_at
    end

    def title
      event.title
    end

    def sort_key
      [ 1, starts_at.to_i, 0, event.id ]
    end

    def to_partial_path
      "calendar/event_entry"
    end
  end
end
