module TodayHelper
  # Directions to the event in whichever maps app this device uses - see
  # DirectionsLink for why the app and the web get different URLs.
  def directions_url(event)
    DirectionsLink.new(event, platform: native_platform).url
  end

  # "Today", "Tomorrow", or "Tue, Dec 22" - how a day reads in an agenda.
  def agenda_day_label(date, today)
    case date
    when today then "Today"
    when today + 1.day then "Tomorrow"
    else date.strftime("%a, %b %-d")
    end
  end

  # "10:00–12:00"
  def event_time_window(event)
    safe_join([ event.starts_at.strftime("%H:%M"), event.ends_at.strftime("%H:%M") ], "\u2013")
  end

  # The hero card's eyebrow: where this event sits relative to now.
  def next_up_status(schedule, event)
    return "Happening now" if schedule.in_progress?(event)

    day = agenda_day_label(event.starts_at.to_date, schedule.today)
    minutes = ((event.prep_starts_at - schedule.now) / 60).ceil
    return day unless day == "Today" && minutes.positive?

    "Today | on site in #{format_drive_time(minutes)}"
  end

  # The header's live-context line, e.g. "You're hosting 2 events today |
  # 5 requests awaiting assignment".
  def today_summary(briefing)
    parts = []
    if briefing.show_schedule?
      hosting = briefing.schedule.today_events.size
      parts << (hosting.zero? ? "Nothing to host today" : "You're hosting #{pluralize(hosting, 'event')} today")
    end
    if (operations = briefing.operations)
      parts << "#{pluralize(operations.awaiting_assignment_count, 'request')} awaiting assignment"
    end
    parts.join(" | ")
  end

  # The meta line under an agenda row's title: "Woodland | 42m drive |
  # 3/7 packed". checklist: only where event_material_items is preloaded
  # (the host's own schedule) - the account-wide lists don't load it.
  def agenda_row_details(event, checklist: false)
    progress = ChecklistProgress.for(event) if checklist
    [
      event.venue_name.presence || event.city,
      ("#{format_drive_time(event.drive_time_minutes)} drive" if event.drive_time_minutes),
      ("#{progress.checked}/#{progress.total} packed" if progress&.any?)
    ].compact_blank.join(" | ")
  end
end
