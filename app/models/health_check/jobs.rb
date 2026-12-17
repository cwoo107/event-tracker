require "sidekiq/api"

# Sidekiq's Redis answers and at least one worker process has beaten
# recently, so enqueued jobs (emails, drive times, calendar sync, cron)
# actually run.
class HealthCheck::Jobs
  # A worker beats about every 10 seconds; Sidekiq forgets one silent for 60.
  STALE_AFTER = 60.seconds

  def name = "jobs"

  def call
    Sidekiq.redis { _1.call("PING") } == "PONG" &&
      Sidekiq::ProcessSet.new.any? { _1["beat"].to_f > STALE_AFTER.ago.to_f }
  end
end
