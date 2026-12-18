# One month of the calendar screen: a Sunday-first grid of DayCells, each
# holding that day's entries in display order - all-day items first, then
# by start time. Three kinds of entry (see calendar_month/*):
#
# - EventEntry       an app event, on its start date
# - TravelDayEntry   an overnight event's travel day, on its travel_date
# - ExternalEntry    a Google Calendar item, on every day it spans (only
#                    when the account has a Google connection, and not
#                    while filtering by host - they have no host)
#
# Optionally filtered by host with EventFilter's liaison values ("12",
# "unassigned", "user-7"). The pacing figures always cover the whole team.
class CalendarMonth
  DayCell = Struct.new(:date, :in_month, :entries, keyword_init: true) do
    def events
      entries.grep(EventEntry).map(&:event)
    end
  end

  def initialize(account:, year:, month:, pool: nil, liaison: nil)
    @account = account
    @date = Date.new(year, month, 1)
    @pool = (pool || account.liaisons.active).to_a
    @filter = EventFilter.new(account: account, params: { liaison: liaison.to_s })
  end

  # The normalized host filter ("all" when none or unrecognized).
  def liaison
    @filter.liaison
  end

  def filtered?
    liaison != "all"
  end

  def google_events?
    return @google_events if defined?(@google_events)

    @google_events = !filtered? && @account.google_calendar_connection.present?
  end

  def cell_for(date)
    weeks.flatten.find { |cell| cell.date == date }
  end

  def include?(date)
    date.year == year && date.month == month
  end

  # The day the phone layout lists under the grid: the one asked for when
  # it's in this month, otherwise today if this is the current month,
  # otherwise the 1st.
  def agenda_cell(requested, today:)
    date = [ requested, today ].compact.find { |day| include?(day) } || @date
    cell_for(date)
  end

  def year
    @date.year
  end

  def month
    @date.month
  end

  def label
    @date.strftime("%B %Y")
  end

  def previous_month
    @date.prev_month
  end

  def next_month
    @date.next_month
  end

  # A 2D grid: each row is one calendar week (always starting Sunday
  # regardless of Rails' configured week start, to match a conventional
  # month-calendar layout), padded with the trailing days of the prior/next
  # month so every row has 7 cells.
  def weeks
    @weeks ||= build_weeks
  end

  def week_number_range
    iso_weeks = weeks.flatten.map { |cell| cell.date.strftime("%V").to_i }.uniq.sort
    return iso_weeks.first.to_s if iso_weeks.size == 1

    "#{iso_weeks.first}-#{iso_weeks.last}"
  end

  # Events actually within the calendar month (not the padding days from
  # adjacent months shown in the grid) that count toward pacing.
  def filled_slots
    events_in_month.counted_toward_load.count
  end

  def total_slots
    distinct_weeks = weeks.size
    @pool.size * AssignmentSetting.for(@account).weekly_target * distinct_weeks
  end

  private

  def build_weeks
    first_day = @date.beginning_of_month
    first_grid_day = first_day - first_day.wday.days
    last_day = @date.end_of_month
    last_grid_day = last_day + (6 - last_day.wday).days
    grid = first_grid_day..last_grid_day

    entries_by_date = entries_by_date(grid)

    grid.each_slice(7).map do |week_dates|
      week_dates.map do |date|
        DayCell.new(date: date, in_month: date.month == month, entries: entries_by_date[date].sort_by(&:sort_key))
      end
    end
  end

  def entries_by_date(grid)
    by_date = Hash.new { |hash, date| hash[date] = [] }
    (event_entries(grid) + external_entries(grid)).each do |entry|
      entry.dates.each { |date| by_date[date] << entry if grid.cover?(date) }
    end
    by_date
  end

  # One query for both the events starting in the grid and the travel
  # days falling in it, hosts preloaded (labels and colors read them).
  def event_entries(grid)
    times = grid.first.beginning_of_day..grid.last.end_of_day
    scope = @filter.events
    events = scope.where(starts_at: times)
                  .or(scope.where(overnight_approved: true, travel_date: grid).where.not(status: :cancelled))

    events.flat_map do |event|
      entries = []
      entries << EventEntry.new(event) if times.cover?(event.starts_at)
      entries << TravelDayEntry.new(event) if event.travel_day? && !event.cancelled? && grid.cover?(event.travel_date)
      entries
    end
  end

  def external_entries(grid)
    return [] unless google_events?

    @account.external_calendar_events.overlapping(grid.first.beginning_of_day..grid.last.end_of_day)
            .chronological.map { |external| ExternalEntry.new(external) }
  end

  def events_in_month
    @account.events.where(starts_at: @date.beginning_of_month.beginning_of_day..@date.end_of_month.end_of_day)
  end
end
