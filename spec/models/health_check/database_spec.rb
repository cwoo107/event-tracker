require "rails_helper"

RSpec.describe HealthCheck::Database do
  let(:pool) { ActiveRecord::Base.connection_pool }

  it "passes against the real database with PostGIS and no pending migrations" do
    expect(described_class.new.call).to be(true)
  end

  it "fails when a migration is pending" do
    allow(pool).to receive(:migration_context).and_return(instance_double(ActiveRecord::MigrationContext, needs_migration?: true))

    expect(described_class.new(pool:).call).to be(false)
  end

  it "caps its queries with a statement timeout" do
    statements = []
    callback = ->(*, payload) { statements << payload[:sql] }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { described_class.new.call }

    expect(statements).to include("SET LOCAL statement_timeout = #{described_class::STATEMENT_TIMEOUT_MS}")
  end

  it "raises when PostGIS is missing" do
    allow(pool.lease_connection).to receive(:select_value).with("SELECT PostGIS_Version()")
      .and_raise(ActiveRecord::StatementInvalid, "function postgis_version() does not exist")

    expect { described_class.new(pool:).call }.to raise_error(ActiveRecord::StatementInvalid)
  end
end
