# Presentation for the calendar screen's entries (CalendarMonth::*Entry):
# the compact bar in a day cell, or a full-width row in the day pop-up.
module CalendarHelper
  ENTRY_BAR_CLASS = "pointer-events-auto block text-[10px] leading-tight px-1.5 py-0.5 rounded truncate".freeze
  ENTRY_ROW_CLASS = "flex items-center gap-2 text-[13px] leading-tight px-2.5 py-2 rounded-md min-w-0".freeze

  def calendar_entry_class(row)
    row ? ENTRY_ROW_CLASS : ENTRY_BAR_CLASS
  end

  # "All day" / "09:00–10:00"
  def calendar_entry_time(entry)
    return "All day" if entry.all_day?

    safe_join([ entry.starts_at.strftime("%H:%M"), entry.ends_at.strftime("%H:%M") ], "–")
  end

  # A travel day is drawn in its event's lead host color (neutral when
  # nobody's hosting yet), like the event's own marker ring.
  def travel_day_color(event)
    event.lead_assignment&.host_color || EventsHelper::UNASSIGNED_BORDER
  end

  # calendar_path params that keep the current host filter.
  def calendar_filter_params(calendar)
    calendar.filtered? ? { liaison: calendar.liaison } : {}
  end

  # Host filter pill: a link, or a span with aria-current when selected.
  # The phone layout passes its turbo frame (so filtering reloads only the
  # frame), the day it's showing, and taller thumb-sized pills.
  def calendar_host_filter_pill(calendar, value, label, color: nil, frame: nil, day: nil, size_class: "py-1")
    dot = color ? tag.span(class: "w-2 h-2 rounded-full flex-none", style: "background: #{color}") : nil
    content = safe_join([ dot, label ].compact)
    base = "inline-flex items-center gap-1.5 px-2.5 #{size_class} rounded-full text-[12px] font-medium flex-none whitespace-nowrap"

    if calendar.liaison == value
      tag.span(content, class: "#{base} bg-brand-700 text-white", aria: { current: "page" })
    else
      link_to content, calendar_path(year: calendar.year, month: calendar.month, day: day&.iso8601, liaison: (value unless value == "all")),
              class: "#{base} bg-slate-100 text-slate-600 hover:bg-slate-200 active:bg-slate-200",
              data: ({ turbo_frame: frame, **native_haptic_data(:selection) } if frame)
    end
  end

  # One dot in a phone month cell, in the same color language as the
  # desktop bars: a hosted event in its host's color, an unhosted one or a
  # travel day as a ring, a Google item in Google's blue.
  def calendar_entry_dot(entry)
    style =
      case entry
      when CalendarMonth::ExternalEntry then "background: #{entry.external_event.color}"
      when CalendarMonth::TravelDayEntry then "border: 1.5px solid #{travel_day_color(entry.event)}"
      else
        color = entry.event.lead_assignment&.host_color
        color ? "background: #{color}" : "border: 1.5px solid #{EventsHelper::UNASSIGNED_BORDER}"
      end
    tag.span(class: "size-1.5 rounded-full flex-none", style: style)
  end

  # "Wednesday, March 10, today, 3 items" - a phone month cell's label.
  def calendar_day_cell_label(cell, today)
    parts = [ cell.date.strftime("%A, %B %-d") ]
    parts << "today" if cell.date == today
    parts << pluralize(cell.entries.size, "item") if cell.entries.any?
    parts.join(", ")
  end

  # When a Google Calendar item happens, in one line:
  #   "Tue, Oct 14 | All day", "Tue, Oct 14 – Thu, Oct 16 | All day",
  #   "Tue, Oct 14 | 09:00–10:00", "Tue, Oct 14 22:00 – Wed, Oct 15 02:00"
  def external_event_when(external)
    first = external.starts_at
    last = external.ends_at
    day = "%a, %b %-d"

    if external.all_day?
      days = first.to_date == last.to_date ? first.strftime(day) : "#{first.strftime(day)} – #{last.strftime(day)}"
      "#{days} | All day"
    elsif first.to_date == last.to_date
      "#{first.strftime(day)} | #{first.strftime('%H:%M')}–#{last.strftime('%H:%M')}"
    else
      "#{first.strftime("#{day} %H:%M")} – #{last.strftime("#{day} %H:%M")}"
    end
  end
end
