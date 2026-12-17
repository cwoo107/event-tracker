# The primary database answers, has PostGIS, and has every migration run
# (a deploy that skipped migrations is down even if Postgres is up).
class HealthCheck::Database
  # Under HealthCheck::PROBE_SECONDS, so Postgres cancels a hung query itself
  # rather than Ruby interrupting it mid-protocol.
  STATEMENT_TIMEOUT_MS = 2_000

  def initialize(pool: ActiveRecord::Base.connection_pool)
    @pool = pool
  end

  def name = "database"

  def call
    @pool.with_connection do |connection|
      connection.transaction do
        connection.execute("SET LOCAL statement_timeout = #{STATEMENT_TIMEOUT_MS}")
        connection.select_value("SELECT PostGIS_Version()").present? && !@pool.migration_context.needs_migration?
      end
    end
  end
end
