# Shared retry policy for jobs that call Google Calendar (see
# GoogleCalendar::Client for how API errors are classified):
#
# - TransientError (rate limits, 5xx, timeouts): retried with growing,
#   jittered backoff, so a burst of pushes backs off instead of hammering
#   the quota.
# - Any other GoogleCalendar::Error: a few retries, then recorded on the
#   connection (shown on the settings screen) rather than left to retry
#   for days.
# - AuthorizationRevoked: discarded - the client has already flagged the
#   connection as needing a reconnect, and retrying can't fix that.
#
# Subclasses set @connection in #perform so failures can be recorded.
class GoogleCalendarJob < ApplicationJob
  queue_as :google_calendar

  retry_on GoogleCalendar::Error, wait: :polynomially_longer, attempts: 3 do |job, error|
    job.record_google_calendar_failure(error)
  end
  retry_on GoogleCalendar::TransientError, wait: :polynomially_longer, attempts: 10 do |job, error|
    job.record_google_calendar_failure(error)
  end
  discard_on GoogleCalendar::AuthorizationRevoked

  def record_google_calendar_failure(error)
    Rails.error.report(error, handled: true, context: { job: self.class.name, arguments: arguments })
    @connection&.record_sync_error!(error.message)
  end
end
