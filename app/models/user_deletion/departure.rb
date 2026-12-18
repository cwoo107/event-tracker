# What a UserDeletion does to one organization the person belongs to:
#
# - The only member: the organization is deleted with everything in it.
#   Nobody else could ever reach it again, and it holds nothing anyone
#   else depends on.
# - Another admin remains: the person simply leaves.
# - The last admin, with other people still in it: the longest-standing
#   coordinator becomes admin, so the organization is never left with
#   nobody able to manage it. Liaisons aren't candidates - a liaison
#   membership carries their Liaison profile, which an admin can't have.
# - The last admin, with only liaisons left: the person still leaves (a
#   deletion can't be blocked); the organization keeps running for its
#   liaisons until support restores an admin.
class UserDeletion::Departure
  attr_reader :membership

  delegate :account, to: :membership

  def initialize(membership)
    @membership = membership
  end

  # Memoized so the confirmation page and #carry_out! (and every check in
  # between) agree on one answer.
  def deletes_organization?
    return @deletes_organization if defined?(@deletes_organization)

    @deletes_organization = other_memberships.none?
  end

  # The coordinator who becomes admin, or nil when no handover is needed
  # or nobody is eligible.
  def successor
    return if deletes_organization? || !hands_over_admin?
    return @successor if defined?(@successor)

    @successor = other_memberships.coordinator.includes(:user).order(:created_at, :id).first&.user
  end

  def leaves_without_admin?
    !deletes_organization? && hands_over_admin? && successor.nil?
  end

  def carry_out!
    if deletes_organization?
      account.destroy!
    else
      other_memberships.find_by!(user: successor).admin! if successor
      membership.destroy!
    end
  end

  private

  def hands_over_admin?
    return @hands_over_admin if defined?(@hands_over_admin)

    @hands_over_admin = membership.admin? && !other_memberships.admin.exists?
  end

  def other_memberships
    account.account_memberships.where.not(id: membership.id)
  end
end
