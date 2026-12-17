# Queued when a calendar is chosen: pushes every app event in the sync
# window to it (one GoogleCalendarPushJob each, so retries stay per event).
class GoogleCalendarBackfillJob < ApplicationJob
  queue_as :google_calendar

  def perform(connection_id)
    connection = GoogleCalendarConnection.find_by(id: connection_id)
    return unless connection&.syncable?

    connection.events_to_backfill.in_batches(of: 500) do |batch|
      ActiveJob.perform_all_later(batch.pluck(:id).map { |id| GoogleCalendarPushJob.new(id) })
    end
  end
end
