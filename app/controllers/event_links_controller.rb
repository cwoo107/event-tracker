# GET /events/:id/open - the link a push notification or email carries.
# Someone in more than one organization may get one about an event in an
# organization other than the one their session is working in, where
# EventsController (scoped to Current.account) would 404. This switches
# the session to the event's organization first, the way
# AccountSwitchesController does, then shows the event.
#
# It's a GET that changes state, so it stays narrow: the lookup is scoped
# to the person's own organizations (anyone else gets the same 404 as
# before), it only switches when it has to, and it only ever redirects to
# that event.
class EventLinksController < ApplicationController
  def show
    event = Event.where(account: Current.user.accounts).find(params[:id])

    if event.account_id == Current.account&.id
      redirect_to event_path(event)
    else
      Current.session.update!(account: event.account)
      redirect_to event_path(event), notice: "Switched to #{event.account.name}."
    end
  end
end
