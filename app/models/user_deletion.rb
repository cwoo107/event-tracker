# A person permanently deleting their own login (Settings > Delete
# account; App Store guideline 5.1.1(v) requires this to be startable and
# completable inside the app).
#
# What goes: the login itself (email, password, name, job title), every
# session and push device, every organization membership, and each
# Liaison profile's personal details (home city, region, skills, time off,
# load holds). An organization the person is the only member of goes with
# them, events and all, since nobody else could ever reach it again.
#
# What stays: other people's operational records. Events they hosted,
# notes they left and changes they made belong to the organization, so
# they stay - attributed to an anonymous FORMER_MEMBER_NAME rather than to
# the person. That needs a users row for the NOT NULL foreign keys on
# assignments.user_id and notes.author_id, so a person with any such
# history is anonymised in place (a nameless row nobody can sign in as)
# instead of destroyed; anyone without history is destroyed outright.
#
# Upcoming events they were hosting are released back to the triage
# queue first - leaving an anonymous host on next week's event would mean
# nobody turns up.
class UserDeletion
  FORMER_MEMBER_NAME = "Former member".freeze
  # Reserved (RFC 2606): an anonymised login's address can never receive
  # mail or collide with a real one. User#former_member? keys off it.
  ANONYMISED_EMAIL_DOMAIN = "deleted.invalid".freeze

  # Who-last-changed-this columns with no history value of their own and
  # no association on User to nullify them on destroy. Cleared in every
  # case so neither path trips their foreign keys.
  ATTRIBUTION_COLUMNS = {
    AssignmentRule => :updated_by_id,
    AssignmentSetting => :updated_by_id,
    RiskThreshold => :updated_by_id,
    ScoringWeight => :updated_by_id,
    LiaisonLoadHold => :created_by_id,
    EventMaterialItem => :checked_by_id,
    GoogleCalendarConnection => :connected_by_id
  }.freeze

  attr_reader :user

  def initialize(user)
    @user = user
  end

  # One per organization the person belongs to, oldest first, saying what
  # deleting them does to it. The confirmation page lists these, and
  # #perform! carries out exactly what they say.
  def departures
    @departures ||= user.account_memberships.includes(:account).order(:created_at, :id)
                        .map { |membership| Departure.new(membership) }
  end

  def organizations_deleted
    departures.select(&:deletes_organization?).map(&:account)
  end

  def perform!
    ApplicationRecord.transaction do
      departures.select(&:deletes_organization?).each(&:carry_out!)
      release_upcoming_hosting!
      retire_liaison_profiles!
      departures.reject(&:deletes_organization?).each(&:carry_out!)
      forget_devices_and_sessions!
      clear_attributions!
      retains_history? ? anonymise! : user.destroy!
    end
  end

  private

  # Events this person is an active host of that haven't finished yet - in
  # progress or still to come - in the organizations that outlive them.
  # Event times are wall-clock, so "now" is TodayBriefing.local_now: UTC
  # would already count a Pacific afternoon's event as over. Event#unassign!
  # promotes a secondary host if there is one, otherwise puts the event back
  # to unassigned so it shows up on Requests again.
  def release_upcoming_hosting!
    Event.joins(:active_assignments).merge(Assignment.where(user: user))
         .where(ends_at: TodayBriefing.local_now..).where.not(status: %i[completed cancelled])
         .distinct.find_each { |event| event.unassign!(by: user, host: user) }
  end

  # A profile with assignment history stays, deactivated and stripped of
  # personal details, so the event log and host reports keep counting the
  # events it hosted (Liaison#destroyable? - destroying it would cascade
  # through those assignments). One with no history simply goes. Runs while
  # the liaison membership still exists, which Liaison's own validation
  # checks.
  def retire_liaison_profiles!
    user.liaisons.each do |liaison|
      if liaison.destroyable?
        liaison.destroy!
      else
        liaison.liaison_time_offs.destroy_all
        liaison.liaison_load_holds.destroy_all
        liaison.update!(active: false, home_city: nil, region: nil, skills: [])
      end
    end
  end

  # push_devices only exists once native push is set up; a phone must stop
  # receiving this person's notifications either way.
  def forget_devices_and_sessions!
    user.push_devices.destroy_all if user.respond_to?(:push_devices)
    user.sessions.destroy_all
  end

  def clear_attributions!
    ATTRIBUTION_COLUMNS.each { |model, column| model.where(column => user.id).update_all(column => nil) }
  end

  def retains_history?
    Assignment.where(user: user).or(Assignment.where(assigned_by: user)).exists? ||
      Note.where(author: user).exists? ||
      Activity.where(actor: user).exists?
  end

  # The original address is free to register again.
  def anonymise!
    user.update!(name: FORMER_MEMBER_NAME, job_title: nil, password: SecureRandom.base58(48),
                 email_address: "deleted-#{SecureRandom.uuid}@#{ANONYMISED_EMAIL_DOMAIN}")
  end
end
