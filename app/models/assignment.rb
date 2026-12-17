class Assignment < ApplicationRecord
  # Fallback host color for a non-liaison host (a coordinator/admin
  # assigned directly), who has no stored Liaison#color. slate-500.
  NEUTRAL_HOST_COLOR = "#64748b".freeze

  belongs_to :event
  # The host - always set. For a liaison-backed assignment this mirrors
  # liaison.user (see #liaison=); a coordinator/admin can also host an
  # event directly with no Liaison profile at all.
  belongs_to :user
  belongs_to :liaison, optional: true
  belongs_to :assigned_by, class_name: "User", optional: true

  enum :assignment_method, { auto: 0, manual: 1 }, prefix: true
  enum :assignment_status, { accepted: 0, declined: 1 }, prefix: true
  # Prefixed so #primary?/#secondary? don't read as something broader -
  # assignment.role_primary?, Assignment.role_primary, etc.
  enum :role, { primary: 0, secondary: 1 }, prefix: true

  validates :score, numericality: true, allow_nil: true
  validate :liaison_matches_user
  # Covers liaison_id= (which skips #liaison=) and factories/forms that set
  # the id directly.
  before_validation { self.user ||= liaison&.user }
  # Hosts show on the event's Google Calendar copy (see GoogleCalendarSyncable).
  after_commit -> { event&.queue_google_calendar_push },
               if: -> { destroyed? || previously_new_record? || saved_change_to_active? || saved_change_to_role? || saved_change_to_user_id? }

  scope :active, -> { where(active: true) }
  scope :recent_first, -> { order(created_at: :desc) }
  scope :reminder_not_sent, -> { where(reminder_sent_at: nil) }

  # Setting a liaison always sets the host to that liaison's user, so a
  # liaison-backed assignment can never point at someone else.
  def liaison=(liaison)
    super
    self.user = liaison.user if liaison
  end

  def host_name
    user&.name
  end

  def host_initials
    user&.initials
  end

  def host_color
    liaison&.color || NEUTRAL_HOST_COLOR
  end

  private

  def liaison_matches_user
    return unless liaison && user

    errors.add(:user, "must be the liaison's user") unless liaison.user_id == user.id
  end
end
