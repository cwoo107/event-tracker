# Who can be picked as a host for an event: every member of the account
# (admins, coordinators, liaisons), minus anyone already hosting it.
# Split into active liaisons and everyone else so the picker can group
# them - liaisons are the usual choice, other team members the exception.
#
# Scoped to account.users (AccountMembership), which is also what the
# controller must use to look up a submitted user_id - Assignment itself
# doesn't validate membership.
class HostOptions
  def initialize(account:, event: nil)
    @account = account
    @event = event
  end

  def liaison_users
    partitioned.first
  end

  def other_users
    partitioned.last
  end

  def any?
    candidates.any?
  end

  # [[group label, [[name, user_id], ...]], ...] for grouped_options_for_select,
  # empty groups dropped.
  def grouped
    [ [ "Liaisons", liaison_users ], [ "Other team members", other_users ] ]
      .reject { |_, users| users.empty? }
      .map { |label, users| [ label, users.map { |user| [ user.name, user.id ] } ] }
  end

  private

  def candidates
    @candidates ||= begin
      scope = @account.users.order(:name)
      excluded = @event ? @event.active_assignments.map(&:user_id) : []
      excluded.any? ? scope.where.not(id: excluded).to_a : scope.to_a
    end
  end

  def partitioned
    @partitioned ||= begin
      liaison_user_ids = @account.liaisons.active.pluck(:user_id).to_set
      candidates.partition { |user| liaison_user_ids.include?(user.id) }
    end
  end
end
