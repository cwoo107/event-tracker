# Runs Event#refresh_drive_time! (both legs: inbound, and the return to HQ
# when the trip ends here) off the request cycle, so a slow Mapbox
# Directions response never holds up the intake form or an edit save.
# Idempotent - it recomputes from the event's current state and
# neighbours each time - and a no-op for an event deleted since enqueue.
class RefreshDriveTimeJob < ApplicationJob
  queue_as :default

  def perform(event_id)
    Event.find_by(id: event_id)&.refresh_drive_time!
  end
end
