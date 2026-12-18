# GET /today - the native app's first tab and launch screen, and a normal
# page on the web: what this person is hosting next, their week, and, for
# coordinators and admins, an operations glance across the account.
class TodayController < ApplicationController
  def show
    membership = Current.membership
    @briefing = TodayBriefing.new(
      user: Current.user,
      account: Current.account,
      oversees: membership.present? && (membership.admin? || membership.coordinator?),
      liaison: Current.liaison
    )
  end
end
