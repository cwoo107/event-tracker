# Whether the app works end to end, for the uptime monitor behind GET /health.
#
# Each probe has a name and a #call that returns truthy when its piece works.
# A falsy result, any StandardError or running past the time budget fails it.
# Every probe runs, so a failing check shows everything that's down.
#
# External APIs (Mapbox, Google Calendar, Mailgun) are deliberately not
# probed: a third-party blip shouldn't page as our downtime, and calling them
# on every monitor hit costs money.
class HealthCheck
  # Backstop per probe, so the endpoint answers well inside the monitor's
  # request timeout even when a dependency hangs.
  PROBE_SECONDS = 3

  def self.default_probes = [ Database.new, Cache.new, Jobs.new ]

  def initialize(probes: self.class.default_probes)
    @probes = probes
  end

  def healthy? = results.values.all?

  # Only names and ok/fail: the endpoint is public, so details go to the log.
  def as_json(*)
    {
      "status" => healthy? ? "ok" : "fail",
      "checks" => results.transform_values { _1 ? "ok" : "fail" }
    }
  end

  private

  def results
    @results ||= @probes.to_h { [ _1.name, passes?(_1) ] }
  end

  def passes?(probe)
    return true if Timeout.timeout(PROBE_SECONDS) { probe.call }

    Rails.logger.error("Health check #{probe.name} failed")
    false
  rescue StandardError => error
    Rails.logger.error("Health check #{probe.name} failed: #{error.class}: #{error.message}")
    false
  end
end
