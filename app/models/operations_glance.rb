# The coordinator's view of the whole account from the Today screen: how
# much is waiting on triage and which of it is most pressing, who's out
# hosting today and tomorrow, and anything coming up that's short a host.
# Each list is a single query with hosts preloaded; nothing is per-event.
class OperationsGlance
  URGENT_REQUEST_LIMIT = 4
  # How far ahead "short a host" looks - far enough to still find a
  # second liaison, close enough that it's genuinely pressing.
  STAFFING_LOOKAHEAD_DAYS = 14
  # Event#requires_second_liaison?'s fallback when the account has no
  # co-staffing rule saved yet. Kept in step by operations_glance_spec.
  DEFAULT_CO_STAFFING_THRESHOLD = 500

  attr_reader :now

  # now: the app's wall-clock "now" (see TodayBriefing.local_now).
  def initialize(account:, now:)
    @account = account
    @now = now
  end

  def today
    now.to_date
  end

  def tomorrow
    today + 1.day
  end

  # Same definition as the Requests screen and its tab badge (every
  # unassigned event), so the numbers agree wherever they appear.
  def awaiting_assignment_count
    @awaiting_assignment_count ||= @account.events_awaiting_assignment.count
  end

  # The unassigned events that start soonest - the ones to triage first.
  # Past-dated requests stay on the Requests screen; they're not urgent.
  def urgent_requests
    @urgent_requests ||= @account.events_awaiting_assignment
                                 .where(starts_at: today.beginning_of_day..)
                                 .includes(:event_type)
                                 .order(:starts_at, :id)
                                 .limit(URGENT_REQUEST_LIMIT)
                                 .to_a
  end

  def happening_today
    @happening_today ||= scheduled_on(today)
  end

  def happening_tomorrow
    @happening_tomorrow ||= scheduled_on(tomorrow)
  end

  # Hosted events coming up whose attendance is over the co-staffing
  # threshold but which still have only one active host - the same rule
  # as Event#requires_second_liaison? && !co_staffed?, pushed into SQL.
  def short_staffed
    @short_staffed ||= @account.events.assigned
                               .where(starts_at: today.beginning_of_day..(today + STAFFING_LOOKAHEAD_DAYS.days).end_of_day)
                               .where("events.estimated_attendees > ?", co_staffing_threshold)
                               .where(<<~SQL.squish)
                                 (SELECT COUNT(*) FROM assignments
                                  WHERE assignments.event_id = events.id AND assignments.active) < 2
                               SQL
                               .includes(:event_type, active_assignments: [ :user, :liaison ])
                               .order(:starts_at, :id)
                               .to_a
  end

  # Over and packed up - dims the row in today's team list.
  def finished?(event)
    event.teardown_ends_at < now
  end

  # Both kinds of "needs a host" in one list, soonest first.
  def needing_hosts
    (urgent_requests + short_staffed).sort_by { |event| [ event.starts_at, event.id ] }
  end

  def needs_attention?
    urgent_requests.any? || short_staffed.any?
  end

  private

  def scheduled_on(date)
    @account.events.where.not(status: :cancelled)
            .where(starts_at: date.all_day)
            .includes(:event_type, active_assignments: [ :user, :liaison ])
            .order(:starts_at, :id)
            .to_a
  end

  # Floored: the rule is stored as a decimal but compared against a whole
  # number of attendees, and "more than 100.5" means "more than 100".
  def co_staffing_threshold
    (@account.assignment_rules.threshold_for("co_staffing_attendee_threshold") || DEFAULT_CO_STAFFING_THRESHOLD).floor
  end
end
