# Google -> app for one connection (see GoogleCalendar::Pull). Queued by
# GoogleCalendarPollJob every few minutes, by "Sync now", and when a
# calendar is chosen.
class GoogleCalendarPullJob < GoogleCalendarJob
  def perform(connection_id)
    @connection = GoogleCalendarConnection.find_by(id: connection_id)
    return unless @connection&.syncable?

    GoogleCalendar::Pull.new(@connection).run!
  end
end
