# An admin removing a liaison from their organization (Liaisons > Delete).
# Only for a profile with no assignment history (Liaison#destroyable?) -
# anyone who has hosted is deactivated instead, so the event log keeps
# counting their events.
#
# What it takes away is this organization, nothing more:
#
# - The person also belongs to another organization: their profile and
#   membership here go, along with any session still working in this
#   one. Their login, and their access everywhere else, stay.
# - This is their only organization: without it the login reaches
#   nothing, so they go the way a self-service UserDeletion goes -
#   anonymised in place when something here still points at them (a note
#   they wrote, a change they made), destroyed outright otherwise.
#   A material item they ticked off stays ticked, just no longer
#   attributed (UserDeletion::ATTRIBUTION_COLUMNS).
class LiaisonRemoval
  attr_reader :liaison

  delegate :user, :account, to: :liaison

  def initialize(liaison)
    @liaison = liaison
  end

  def perform!
    ApplicationRecord.transaction do
      if belongs_elsewhere?
        liaison.destroy!
        UserDeletion::Departure.new(membership).carry_out!
        user.sessions.where(account: account).destroy_all
      else
        UserDeletion.new(user).perform!
      end
    end
  end

  private

  def membership
    user.account_memberships.find_by!(account: account)
  end

  def belongs_elsewhere?
    user.account_memberships.where.not(account: account).exists?
  end
end
