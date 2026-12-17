module GoogleCalendarConnectionsHelper
  GOOGLE_CALENDAR_STATUS_BADGES = {
    needs_reconnect: [ "Reconnect needed", "text-rose-700 bg-rose-50" ],
    error: [ "Sync error", "text-rose-700 bg-rose-50" ],
    syncing: [ "Syncing", "text-brand-700 bg-brand-50" ],
    choose_calendar: [ "Choose a calendar", "text-slate-600 bg-slate-100" ]
  }.freeze

  # The why (the error message) goes in the tooltip.
  def google_calendar_status_badge(connection)
    label, colors = GOOGLE_CALENDAR_STATUS_BADGES.fetch(connection.sync_status)
    tag.span(label, title: connection.last_sync_error.presence,
                    class: "text-[11px] font-semibold uppercase tracking-wide px-2 py-1 rounded-md #{colors}")
  end
end
