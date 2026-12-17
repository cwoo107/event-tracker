# Deletes a destroyed Event's Google events. Takes the ids rather than the
# event, which no longer exists by the time this runs. Deleting something
# already gone counts as success, so retries are safe.
class GoogleCalendarRemovalJob < GoogleCalendarJob
  def perform(account_id, google_event_ids)
    @connection = GoogleCalendarConnection.find_by(account_id: account_id)
    return unless @connection&.syncable?

    client = @connection.client
    Array(google_event_ids).each { |google_event_id| client.delete_event(google_event_id) }
  end
end
