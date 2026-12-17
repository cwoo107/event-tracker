# Recurring (sidekiq-cron, config/schedule.yml): fans out one pull per
# syncable connection, so one slow or failing account never holds up the
# rest.
class GoogleCalendarPollJob < ApplicationJob
  queue_as :google_calendar

  def perform
    jobs = GoogleCalendarConnection.syncable.pluck(:id).map { |id| GoogleCalendarPullJob.new(id) }
    ActiveJob.perform_all_later(jobs)
  end
end
