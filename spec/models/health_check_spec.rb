require "rails_helper"

RSpec.describe HealthCheck do
  def probe(name, &call) = Struct.new(:name) { define_method(:call, &call) }.new(name)

  let(:passing) { probe("database") { true } }

  it "is healthy and reports ok when every probe passes" do
    check = described_class.new(probes: [ passing, probe("cache") { "PONG" } ])

    expect(check).to be_healthy
    expect(check.as_json).to eq("status" => "ok", "checks" => { "database" => "ok", "cache" => "ok" })
  end

  it "fails on a falsy probe but still runs and reports the rest" do
    ran = []
    check = described_class.new(probes: [ probe("cache") { ran << :cache; false }, probe("jobs") { ran << :jobs; true } ])

    expect(check).not_to be_healthy
    expect(check.as_json).to eq("status" => "fail", "checks" => { "cache" => "fail", "jobs" => "ok" })
    expect(ran).to eq([ :cache, :jobs ])
  end

  it "fails a probe that raises, logging the error but keeping it out of the JSON" do
    allow(Rails.logger).to receive(:error)
    check = described_class.new(probes: [ probe("database") { raise ActiveRecord::ConnectionNotEstablished, "db.internal:5432 refused" }, probe("cache") { true } ])

    expect(check.as_json).to eq("status" => "fail", "checks" => { "database" => "fail", "cache" => "ok" })
    expect(check.as_json.to_s).not_to include("db.internal")
    expect(Rails.logger).to have_received(:error).with(/database.*ActiveRecord::ConnectionNotEstablished.*db\.internal/)
  end

  it "fails a probe that runs past its time budget" do
    stub_const("HealthCheck::PROBE_SECONDS", 0.05)
    check = described_class.new(probes: [ probe("jobs") { sleep 1 } ])

    expect(check).not_to be_healthy
  end

  it "runs each probe once however often it's asked" do
    calls = 0
    check = described_class.new(probes: [ probe("cache") { calls += 1 } ])

    3.times { check.healthy? && check.as_json }
    expect(calls).to eq(1)
  end

  it "probes the database, cache and jobs by default" do
    expect(described_class.default_probes.map(&:name)).to eq(%w[database cache jobs])
  end
end
