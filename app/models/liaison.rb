class Liaison < ApplicationRecord
  include Activatable
  include Initialing

  # Fixed coverage-area taxonomy shown on the Liaisons screen and used to
  # score "regional familiarity". A liaison's home region, not a hard
  # boundary on which events they can be offered.
  REGIONS = [
    "East Bay/Delta",
    "Sacramento Valley",
    "North Coast",
    "Far North",
    "South Bay/Peninsula",
    "Central Valley",
    "Sierra/Foothills",
    "Nevada"
  ].freeze

  belongs_to :account
  belongs_to :user
  # update_only: true - without it, Rails' nested-attributes machinery
  # only updates the existing associated record when the submitted
  # attributes include its id; with neither an id field in the form nor
  # this option, every update built a brand new User instead of updating
  # the real one (hence "password can't be blank" / "email already
  # taken" on what should have been a plain profile edit). For a
  # belongs_to like this, there's only ever at most one possible User to
  # update - no id needed to disambiguate, so always update in place.
  accepts_nested_attributes_for :user, update_only: true

  has_many :liaison_time_offs, dependent: :destroy
  has_many :assignments, dependent: :destroy
  has_many :active_assignments, -> { where(active: true) }, class_name: "Assignment", inverse_of: :liaison
  has_many :events, through: :assignments # full history, including reassigned-away events
  has_many :current_events, through: :active_assignments, source: :event
  has_many :liaison_load_holds, dependent: :destroy

  validates :color, presence: true, uniqueness: { scope: :account_id },
            format: { with: /\A#[0-9A-Fa-f]{6}\z/, message: "must be a hex color like #1F8A4C" }
  validates :region, inclusion: { in: REGIONS }, allow_blank: true
  validate :user_has_liaison_role
  validate :stays_retired_once_departed, on: :update
  before_validation :ensure_membership_liaison_role
  # Persisting the bumped/found membership has to wait until after create:
  # for a brand-new user (the normal "add a liaison" flow, built via
  # accepts_nested_attributes_for) user.id doesn't exist yet during
  # validation, and belongs_to's own autosave only guarantees it's saved
  # once Liaison itself saves - not before. Running in the same
  # create transaction still means a rollback if it fails.
  after_create :persist_membership_for_account

  delegate :email_address, :name, :former_member?, to: :user
  alias_method :display_name, :name

  # A hard delete would cascade through dependent: :destroy on assignments
  # (see LiaisonsController#destroy), wiping out real historical records -
  # anyone who's actually been assigned something should be deactivated,
  # not destroyed.
  def destroyable?
    assignments.none?
  end

  # Comma-separated form input for the `skills` array column - keeps the
  # form from needing to know it's talking to a Postgres array, same idea
  # as Event's latitude=/longitude= writers for the geocoder.
  def skills_text
    skills.join(", ")
  end

  def skills_text=(value)
    self.skills = value.to_s.split(",").map(&:strip).reject(&:blank?)
  end

  # Whole weeks of approved time off overlapping the given calendar year,
  # rounded to the nearest week so a single day off doesn't zero out a week
  # of capacity.
  def vacation_weeks(year = Date.current.year)
    (vacation_days(year) / 7.0).round
  end

  def available_weeks(year = Date.current.year)
    [ AssignmentSetting.for(account).work_weeks_per_year - vacation_weeks(year), 0 ].max
  end

  def annual_target(year = Date.current.year)
    AssignmentSetting.for(account).weekly_target * available_weeks(year)
  end

  def active_load_hold
    liaison_load_holds.where("ends_on >= ?", Date.current).order(:ends_on).first
  end

  # --- Scoring-engine support -------------------------------------------
  # Shared queries used by more than one Scoring::Criteria/Rules class, so
  # each stays focused on its own math rather than repeating joins.

  def events_in_week(date)
    active_assignments.joins(:event).merge(Event.in_week_of(date))
  end

  # Generic range-based aggregates - the YTD-flavored methods below are
  # thin wrappers over these, and DashboardReport uses these directly to
  # support its FY/quarter/last-30-days toggle without duplicating the
  # underlying queries for each window.
  def event_count(range)
    active_assignments.joins(:event).merge(Event.counted_toward_load.where(starts_at: range)).count
  end

  # Every leg actually driven: each event's inbound leg plus its return
  # leg (present only when the trip goes back to HQ from that event), so
  # a chained HQ -> E1 -> E2 -> HQ day counts each mile exactly once.
  def drive_hours(range)
    active_assignments.joins(:event).merge(Event.counted_toward_load.where(starts_at: range))
                       .sum("COALESCE(events.drive_time_seconds, 0) + COALESCE(events.return_drive_time_seconds, 0)") / 3600.0
  end

  def miles(range)
    active_assignments.joins(:event).merge(Event.counted_toward_load.where(starts_at: range))
                       .sum("COALESCE(events.drive_distance_meters, 0) + COALESCE(events.return_drive_distance_meters, 0)") / 1609.344
  end

  def weekend_count(range)
    active_assignments.joins(:event).merge(Event.counted_toward_load.where(starts_at: range)).merge(Event.weekend).count
  end

  # Round-trip drive hours accumulated this calendar year through
  # reference_date, feeding the "drive time" criterion's team-average
  # comparison.
  def ytd_drive_hours(reference_date: Date.current)
    drive_hours(year_range(reference_date))
  end

  def miles_ytd(reference_date: Date.current)
    miles(year_range(reference_date))
  end

  def ytd_event_count(reference_date: Date.current)
    event_count(year_range(reference_date))
  end

  # Plain count of weekend events YTD - callers apply their own weighting
  # (e.g. the "weekend weighting" criterion's 1.5x) rather than baking one
  # multiplier in here, since the hard annual-cap rule wants a plain count.
  def weekend_events_ytd(reference_date: Date.current)
    weekend_count(year_range(reference_date))
  end

  # One entry per week for the last `weeks` weeks (inclusive of the current
  # one), oldest first - feeds the liaison profile's "load history" bar
  # chart and (via DashboardReport's org-wide equivalent) the dashboard's
  # weekly pacing chart. Same shape as DashboardReport#weekly_pacing_series
  # so both can share one chart-data helper.
  def weekly_pacing_history(weeks: 12, reference_date: Date.current)
    target = AssignmentSetting.for(account).weekly_target

    Array.new(weeks) do |i|
      week_start = reference_date.to_date.beginning_of_week - (weeks - 1 - i).weeks
      count = events_in_week(week_start).count
      { week_start: week_start, count: count, over_target: count > target }
    end
  end

  # Time off that hasn't ended yet, soonest first - the profile's "Time off"
  # list (the scoring engine reads liaison_time_offs directly). "Today" is
  # the local day (TodayBriefing.local_now): by UTC, time off ending today
  # would vanish from the list mid-afternoon in California.
  def upcoming_time_offs(reference_date: TodayBriefing.local_now.to_date)
    liaison_time_offs.where(ends_on: reference_date..).order(:starts_on)
  end

  def upcoming_events(limit: 8, reference_date: Date.current)
    current_events.where("starts_at >= ?", reference_date.beginning_of_day).order(:starts_at).limit(limit)
  end

  # The liaison's long-haul (>= threshold_miles) assignment on the given
  # date, if any - used to detect back-to-back long-distance travel.
  def long_haul_assignment_on(date, threshold_miles)
    active_assignments.joins(:event).includes(:event)
                       .merge(Event.where(starts_at: date.beginning_of_day..date.end_of_day))
                       .detect { |assignment| (assignment.event.longest_leg_distance_miles || 0) >= threshold_miles.to_f }
  end

  # #membership_for_account's memo is about one save; a reload starts
  # over, so the membership is looked up again rather than trusted.
  def reload(*)
    @membership_for_account = nil
    super
  end

  private

  def year_range(reference_date)
    Date.new(reference_date.year, 1, 1).beginning_of_day..reference_date.end_of_day
  end

  def vacation_days(year)
    year_start = Date.new(year, 1, 1)
    year_end = Date.new(year, 12, 31)

    liaison_time_offs.sum do |time_off|
      overlap_start = [ time_off.starts_on, year_start ].max
      overlap_end = [ time_off.ends_on, year_end ].min
      overlap_end >= overlap_start ? (overlap_end - overlap_start + 1).to_i : 0
    end
  end

  def user_has_liaison_role
    return unless user && account

    errors.add(:user, "must have the liaison role") unless membership_for_account&.liaison?
  end

  # A profile outlives its person's membership when they leave (UserDeletion
  # keeps it, deactivated, for the event log). The membership lookup below
  # would quietly build a fresh one that's never saved, so without this an
  # admin could flip the profile back on and put someone who can't sign in
  # back in the auto-assign pool.
  def stays_retired_once_departed
    return unless will_save_change_to_active?(to: true) && membership_for_account&.new_record?

    errors.add(:active, "can't be turned back on - #{name} is no longer a member of this organization")
  end

  # accepts_nested_attributes_for builds `user` with no knowledge of this
  # liaison's account - without this, a liaison created via
  # Current.account.liaisons.new(user_attributes: {...}) would build a
  # User with no membership to this account at all. Bumps a fresh/default
  # (coordinator) membership up to liaison; leaves an existing admin's
  # membership alone rather than downgrading them, which then fails
  # #user_has_liaison_role below - same as the old code refusing to give
  # an admin a Liaison profile.
  def ensure_membership_liaison_role
    return unless user && account

    membership_for_account.role = :liaison if membership_for_account.coordinator?
  end

  def persist_membership_for_account
    membership_for_account&.save!
  end

  # Memoized so before_validation and the validation that follows it agree
  # on the same (possibly still-unsaved) membership record, rather than
  # each independently find_or_initialize_by-ing a fresh, un-bumped one.
  def membership_for_account
    return nil unless user && account

    @membership_for_account ||= user.account_memberships.find_or_initialize_by(account_id: account.id)
  end
end
