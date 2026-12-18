# The app's More tab: who you're signed in as, and everything the web nav
# and account menu offer beyond the four main tabs (liaisons, dashboard,
# settings, switching organizations, signing out). It's an ordinary page, so
# it works on the mobile web too.
class MoreController < ApplicationController
  def show
    @membership = Current.membership
    @liaison = Current.liaison
    @other_accounts = Current.user.accounts.where.not(id: Current.account.id).order(:name)
  end
end
