# Everything the Today screen (the native app's first tab) shows one
# person, composed by what they do rather than branched by role: their own
# hosting when they host, the account-wide operations glance when they
# coordinate, and both - in a sensible order - when they do both.
class TodayBriefing
  # Event times are stored as wall-clock values in Time.zone (UTC) with no
  # per-event zone, so "10:00" means 10:00 where the event happens (see
  # GoogleCalendar). "Now" and "today" have to be read the same way, or a
  # Pacific evening would already be tomorrow here. GoogleCalendar.time_zone
  # is the app's one setting for where its events happen.
  def self.local_now(at = Time.current)
    GoogleCalendar.from_google_time(at)
  end

  attr_reader :user, :now

  # oversees: whether this person triages and staffs the account's events
  # (admin or coordinator). liaison: their Liaison profile here, if any.
  def initialize(user:, account:, oversees:, liaison: nil, now: self.class.local_now)
    @user = user
    @account = account
    @oversees = oversees
    @liaison = liaison
    @now = now
  end

  def today
    now.to_date
  end

  def greeting
    case now.hour
    when 5...12 then "Good morning"
    when 12...17 then "Good afternoon"
    else "Good evening"
    end
  end

  def first_name
    user.name.split.first
  end

  def schedule
    @schedule ||= HostSchedule.new(user: user, account: @account, now: now)
  end

  def operations
    return @operations if defined?(@operations)

    @operations = (OperationsGlance.new(account: @account, now: now) if @oversees)
  end

  # Liaisons always see their schedule, even an empty one - it's their
  # job. Anyone else sees it only when they actually have something on it.
  def show_schedule?
    @liaison.present? || !schedule.empty?
  end

  # A coordinator who also hosts sees their own day first when they're out
  # today or tomorrow; otherwise the account comes first.
  def schedule_first?
    return true unless operations

    next_up = schedule.next_up
    next_up.present? && next_up.starts_at.to_date <= today + 1.day
  end

  # Time off covering today, for a liaison - turns an empty schedule into
  # "enjoy your time off" rather than "nothing scheduled".
  def time_off
    return @time_off if defined?(@time_off)

    @time_off = @liaison&.liaison_time_offs&.covering(today)&.order(:ends_on)&.last
  end
end
