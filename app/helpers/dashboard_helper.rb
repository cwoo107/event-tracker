# View helpers for the dashboard's event log (see EventLog) and its
# operations section (see DashboardReport).
module DashboardHelper
  # The secondary button, laid out for a leading icon.
  def dashboard_secondary_button_class
    "inline-flex items-center gap-1.5 #{btn_class(:secondary)}"
  end

  # [value, label] for the reporting-period segments, e.g. "FY 2026", "Q4".
  def reporting_period_options(reference_date: Date.current)
    [
      [ "fy", "FY #{reference_date.year}" ],
      [ "quarter", "Q#{((reference_date.month - 1) / 3) + 1}" ],
      [ "last30", "Last 30 days" ],
      [ "month", "Month" ],
      [ "custom", "Custom" ]
    ]
  end

  def event_log_type_options(log)
    options_for_select([ [ "All event types", "all" ] ] + log.event_types.map { |type| [ type.name, type.id.to_s ] }, log.filter.type)
  end

  def event_log_status_options(log)
    options_for_select(event_status_filter_options.map(&:reverse), log.filter.status)
  end

  # "FY 2026 | Jan 1 – Dec 11, 2026"
  def event_log_period_heading(log)
    "#{log.period.label} | #{log.period.date_range_label}"
  end

  # "130 events | 120 hosted | 6 unassigned | 4 cancelled", skipping zeros.
  def event_log_count_summary(totals)
    parts = [ pluralize(number_with_delimiter(totals.events), "event") ]
    parts << "#{number_with_delimiter(totals.hosted)} hosted" if totals.hosted != totals.events
    parts << "#{number_with_delimiter(totals.unassigned)} unassigned" if totals.unassigned.positive?
    parts << "#{number_with_delimiter(totals.cancelled)} cancelled" if totals.cancelled.positive?
    parts.join(" | ")
  end

  # "Travel Oct 13" for an approved overnight with a travel day, "Yes"
  # without one, nil when there's no overnight.
  def event_log_overnight(event)
    return unless event.overnight_approved?

    event.travel_date ? "Travel #{event.travel_date.strftime('%b %-d')}" : "Yes"
  end

  def stat_tile(label, value)
    tag.div(class: "border border-slate-200 rounded-lg p-3 bg-white print:p-2 print:break-inside-avoid") do
      tag.p(label, class: "text-[11px] text-slate-400 print:text-slate-500") +
        tag.p(value, class: "text-[20px] font-semibold text-slate-900 tabular-nums print:text-[16px]")
    end
  end

  # Share of the largest count, for the inline bars in the breakdown lists.
  def breakdown_bar_percent(count, counts)
    max = counts.map(&:last).max.to_i
    max.positive? ? (count * 100.0 / max).round : 0
  end
end
