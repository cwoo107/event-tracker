# App -> Google for one event (see GoogleCalendar::EventPublisher). Queued
# by GoogleCalendarSyncable; safe to run any number of times.
class GoogleCalendarPushJob < GoogleCalendarJob
  def perform(event_id)
    event = Event.find_by(id: event_id)
    @connection = event&.account&.google_calendar_connection
    return unless @connection&.syncable?

    GoogleCalendar::EventPublisher.new(event, client: @connection.client).publish!
  end
end
