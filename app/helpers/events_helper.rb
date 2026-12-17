module EventsHelper
  STATUS_BG_CLASSES = {
    "assigned" => "bg-brand-700",
    "unassigned" => "bg-slate-400",
    "completed" => "bg-slate-300",
    "cancelled" => "bg-slate-400"
  }.freeze

  def status_bg_class(event)
    STATUS_BG_CLASSES.fetch(event.status, "bg-slate-400")
  end

  # Filter pills on the sidebar - derived from the account's own EventType
  # catalog so it can't drift out of sync with what admins have configured.
  def event_type_filter_options
    [ [ "all", "All types" ] ] + Current.account.event_types.active.order(:name).pluck(:id, :name).map { |id, name| [ id.to_s, name ] }
  end

  # The one place status + liaison map to a color, so the map markers,
  # sidebar row dots, calendar bars, and dashboard list all agree with
  # each other instead of three separate approximations of the same rule:
  #   unassigned          - white fill, neutral border (no liaison yet)
  #   assigned (upcoming) - neutral fill, liaison-colored ring - not
  #                         "locked in" with solid color until it actually
  #                         happens
  #   completed           - solid liaison-colored fill - this event
  #                         happened, its color is now the permanent record
  MarkerStyle = Struct.new(:fill, :border, :text_dark, keyword_init: true)

  NEUTRAL_MARKER_FILL = "#cbd5e1" # slate-300
  UNASSIGNED_BORDER = "#94a3b8" # slate-400

  # The color is the lead host's (Event#lead_assignment, normally the
  # primary): their liaison color, or Assignment::NEUTRAL_HOST_COLOR for a
  # non-liaison host. Preload active_assignments: [:user, :liaison] in lists.
  def marker_style(event)
    color = event.lead_assignment&.host_color

    if color && event.completed?
      MarkerStyle.new(fill: color, border: "#ffffff", text_dark: false)
    elsif color && event.assigned?
      MarkerStyle.new(fill: NEUTRAL_MARKER_FILL, border: color, text_dark: true)
    else
      MarkerStyle.new(fill: "#ffffff", border: UNASSIGNED_BORDER, text_dark: true)
    end
  end

  # "Dana" - the lead host's first name for compact labels (sidebar rows,
  # calendar bars), or nil when nobody's hosting.
  def event_host_first_name(event)
    event.lead_assignment&.host_name&.split&.first
  end

  # Round initials avatar in the host's color (liaison color, or neutral
  # for a non-liaison host). size_classes sets dimensions and type size.
  def host_avatar(assignment, size_classes: "w-9 h-9 text-[12px]")
    tag.div(assignment.host_initials,
            class: "#{size_classes} rounded-full flex items-center justify-center text-white font-semibold flex-none",
            style: "background: #{assignment.host_color}")
  end

  def host_role_label(assignment)
    assignment.role_primary? ? "Primary host" : "Secondary host"
  end

  # Grouped <option>s (Liaisons / Other team members) for the manual host
  # picker - every account member not already hosting the event.
  def host_picker_options(event, selected: nil)
    grouped_options_for_select(HostOptions.new(account: Current.account, event: event).grouped, selected)
  end

  # Compact marker data for the Mapbox Stimulus controller. Only what the
  # map needs to draw and link a pin - full event details are fetched over
  # Turbo when a marker is actually clicked, not embedded here. Color
  # comes from marker_style so the map can't disagree with the sidebar or
  # calendar about what an event's dot should look like.
  def events_for_map(events)
    events.map do |event|
      style = marker_style(event)
      {
        id: event.id,
        path: event_path(event),
        lng: event.longitude,
        lat: event.latitude,
        fill: style.fill,
        border: style.border,
        completed: event.completed?
      }
    end
  end

  def mapbox_access_token
    AppCredentials.mapbox_access_token
  end

  # Shared Tailwind classes for the intake form's text/select/number inputs,
  # so every field looks the same without repeating the class string
  # a dozen times in the view.
  def form_field_class
    "w-full px-3 py-2 text-[13px] rounded-md border border-slate-200 bg-white " \
      "focus:outline-none focus:ring-2 focus:ring-brand-600/20 focus:border-brand-600"
  end

  def form_label_class
    "block text-[13px] font-medium text-slate-700 mb-1"
  end

  # [label, id] pairs for the form's "Driving from" select - see
  # Event#drive_origin_candidates for which events are offered.
  def drive_origin_options(event)
    event.drive_origin_candidates.map do |candidate|
      label = "#{candidate.starts_at.strftime('%a, %b %-d %H:%M')} | #{candidate.title}"
      label += ", #{candidate.city}" if candidate.city.present?
      [ label, candidate.id ]
    end
  end

  # "3h 15m" / "52m" - used by the requests table's Drive column.
  def format_drive_time(minutes)
    return nil if minutes.nil?

    hours, mins = minutes.divmod(60)
    hours.positive? ? "#{hours}h #{mins}m" : "#{mins}m"
  end
end
