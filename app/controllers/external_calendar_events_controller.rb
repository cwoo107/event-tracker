# A Google Calendar item's details, in the calendar's pop-up, with
# "Convert to event" (EventsController#new with external_calendar_event_id).
# Outside the pop-up it's just the calendar month the item falls in.
class ExternalCalendarEventsController < ApplicationController
  include ModalFrame

  def show
    @external_calendar_event = Current.account.external_calendar_events.find(params[:id])
    return if modal_frame_request?

    redirect_to calendar_path(year: @external_calendar_event.starts_at.year, month: @external_calendar_event.starts_at.month)
  end
end
