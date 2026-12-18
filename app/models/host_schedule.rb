# One person's own hosting, laid out for the Today screen: the event to
# get ready for next, the rest of today, the rest of this week by day,
# and what's coming up after that.
#
# Keys off assignments.user_id, so it covers liaison-backed hosts and
# coordinators/admins assigned directly alike (see Assignment#user).
# Everything is one query with what the cards read preloaded - hosts and
# their liaison colors, materials, the drive chain neighbours - so the
# view never goes back to the database per event.
class HostSchedule
  # Far enough ahead that "coming up" is a real planning view, short
  # enough that the screen stays a glance rather than a calendar.
  HORIZON_DAYS = 30
  MAX_EVENTS = 40

  Day = Data.define(:date, :events)

  attr_reader :user, :now

  # now: the app's wall-clock "now" (see TodayBriefing.local_now) - event
  # times are stored as wall-clock values, so "today" has to be too.
  def initialize(user:, account:, now:)
    @user = user
    @account = account
    @now = now
  end

  def today
    now.to_date
  end

  def events
    @events ||= @account.events
                        .where(id: Assignment.active.where(user_id: user.id).select(:event_id))
                        .where.not(status: :cancelled)
                        .where(starts_at: today.beginning_of_day..(today + HORIZON_DAYS.days).end_of_day)
                        .includes(:event_type, :event_material_items, :previous_event, :next_events,
                                  active_assignments: [ :user, :liaison ])
                        .order(:starts_at, :id)
                        .limit(MAX_EVENTS)
                        .to_a
  end

  def empty?
    events.empty?
  end

  # The event to get ready for: the first one whose on-site window (prep
  # through teardown) hasn't finished yet, so an event stays "next" while
  # it's still being run, not only until it starts. One already marked
  # completed is done whatever the clock says - it sits with today's
  # wrapped rows instead.
  def next_up
    return @next_up if defined?(@next_up)

    @next_up = events.detect { |event| !event.completed? && event.teardown_ends_at >= now }
  end

  def in_progress?(event)
    event.on_site_window.cover?(now)
  end

  def finished?(event)
    event.teardown_ends_at < now
  end

  def today_events
    events.select { |event| event.starts_at.to_date == today }
  end

  # Today's other events, earlier ones included (shown as done), in order.
  def rest_of_today
    today_events - [ next_up ]
  end

  # Tomorrow through Sunday, grouped by day.
  def this_week
    days_between(today + 1.day, today.end_of_week)
  end

  # After this week, up to the horizon, grouped by day.
  def coming_up
    days_between(today.end_of_week + 1.day, today + HORIZON_DAYS.days)
  end

  def horizon_days
    HORIZON_DAYS
  end

  private

  def days_between(first_day, last_day)
    return [] if first_day > last_day

    events.reject { |event| event == next_up }
          .select { |event| (first_day..last_day).cover?(event.starts_at.to_date) }
          .group_by { |event| event.starts_at.to_date }
          .map { |date, day_events| Day.new(date: date, events: day_events) }
  end
end
