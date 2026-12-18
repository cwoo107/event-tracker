# View helpers for the events Map | Table screens' shared filter form and
# the events table (see EventFilter for what the filters actually do).
module EventFiltersHelper
  STATUS_BADGE_CLASSES = {
    "unassigned" => "text-slate-600 bg-slate-100",
    "assigned" => "text-brand-700 bg-brand-50",
    "completed" => "text-slate-500 bg-slate-100",
    "cancelled" => "text-rose-700 bg-rose-50"
  }.freeze

  STATUS_LABELS = { "completed" => "Complete" }.freeze

  def event_status_label(status)
    STATUS_LABELS.fetch(status, status.humanize)
  end

  # class_name: extra classes, e.g. a larger size on the event screen in the app.
  def event_status_badge(event, class_name: nil)
    tag.span event_status_label(event.status),
             class: [ "text-[11px] font-medium px-1.5 py-0.5 rounded whitespace-nowrap",
                      STATUS_BADGE_CLASSES.fetch(event.status, STATUS_BADGE_CLASSES["unassigned"]), class_name ]
  end

  # <option>s for the liaison filter select: All / Unassigned, then each
  # active liaison, then (when any exist) members hosting without a
  # Liaison profile under "Other hosts".
  def liaison_filter_options(filter)
    groups = [ [ "Liaisons", filter.liaisons.map { |liaison| [ liaison.name, liaison.id.to_s ] } ] ]
    if filter.other_hosts.any?
      groups << [ "Other hosts", filter.other_hosts.map { |user| [ user.name, "#{EventFilter::OTHER_HOST_PREFIX}#{user.id}" ] } ]
    end

    options_for_select([ [ "All liaisons", "all" ], [ "Unassigned", EventFilter::UNASSIGNED ] ], filter.liaison) +
      grouped_options_for_select(groups, filter.liaison)
  end

  # "84mi | 1h 32m" round trip, or nil when no leg has been calculated.
  def round_trip_drive_summary(event)
    miles = event.total_drive_distance_miles
    minutes = event.total_drive_time_minutes
    return if miles.nil? && minutes.nil?

    [ ("#{number_with_delimiter(miles.round)}mi" if miles), format_drive_time(minutes) ].compact.join(" | ")
  end

  # Header link that flips the table's date sort, keeping every filter.
  def event_date_sort_link(filter)
    next_direction = filter.direction == "asc" ? "desc" : "asc"
    arrow = filter.direction == "asc" ? "M12 19V5M5 12l7-7 7 7" : "M12 5v14M19 12l-7 7-7-7"

    link_to events_path(filter.to_params.merge(dir: next_direction)),
            data: { turbo_action: "advance" },
            aria: { label: "Sort by date, #{next_direction == 'asc' ? 'earliest' : 'latest'} first" },
            class: "inline-flex items-center gap-1 uppercase tracking-wide text-slate-500 hover:text-slate-900" do
      safe_join([ "Date", tag.svg(tag.path(d: arrow), width: 12, height: 12, viewBox: "0 0 24 24", fill: "none",
                                                      stroke: "currentColor", "stroke-width": 2.5, "stroke-linecap": "round",
                                                      "aria-hidden": "true") ])
    end
  end

  # Radio-backed pills/segments styled off :checked (no server-side
  # "active" class), because the filter form sits outside the Turbo Frame
  # it updates - it isn't re-rendered, so CSS has to track the choice.
  FILTER_PILL_CLASS = "px-2.5 py-1 rounded-full text-[12px] font-medium cursor-pointer whitespace-nowrap " \
                      "bg-slate-100 text-slate-600 hover:bg-slate-200 has-[:checked]:bg-brand-700 has-[:checked]:text-white " \
                      "has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-brand-600/30".freeze

  FILTER_SEGMENT_CLASS = "px-3 py-1.5 text-[12px] font-medium rounded-md cursor-pointer whitespace-nowrap " \
                         "bg-white border border-slate-200 text-slate-600 hover:bg-slate-50 " \
                         "has-[:checked]:bg-brand-700 has-[:checked]:border-brand-700 has-[:checked]:text-white " \
                         "has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-brand-600/30".freeze

  # The app's filter chips (events/_filter_chip.html.erb): filled once the
  # select holds anything but its default. Spelled out per default value so
  # Tailwind can see every class.
  FILTER_CHIP_CLASS = "relative flex-none flex items-center h-10 rounded-full border border-slate-200 bg-white text-slate-700 shadow-sm " \
                      "has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-brand-600/30".freeze
  FILTER_CHIP_ACTIVE_CLASSES = {
    "all" => "has-[option:checked:not([value=all])]:bg-brand-700 has-[option:checked:not([value=all])]:border-brand-700 " \
             "has-[option:checked:not([value=all])]:text-white",
    "upcoming" => "has-[option:checked:not([value=upcoming])]:bg-brand-700 has-[option:checked:not([value=upcoming])]:border-brand-700 " \
                  "has-[option:checked:not([value=upcoming])]:text-white"
  }.freeze

  def event_filter_pill_class
    FILTER_PILL_CLASS
  end

  def event_filter_chip_class(default)
    "#{FILTER_CHIP_CLASS} #{FILTER_CHIP_ACTIVE_CLASSES.fetch(default)}"
  end

  def event_filter_segment_class
    FILTER_SEGMENT_CLASS
  end

  def event_status_filter_options
    [ [ "all", "All statuses" ] ] + EventFilter::STATUSES.map { |status| [ status, event_status_label(status) ] }
  end

  def event_timeframe_filter_options
    [ [ "upcoming", "Upcoming" ], [ "past", "Past" ], [ "all", "All dates" ] ]
  end
end
