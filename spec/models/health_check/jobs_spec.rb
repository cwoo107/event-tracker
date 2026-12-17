require "rails_helper"

RSpec.describe HealthCheck::Jobs do
  subject(:probe) { described_class.new }

  def workers(*beats) = beats.map { { "beat" => _1.to_f } }

  let(:redis) { instance_double(RedisClient, call: "PONG") }

  before { allow(Sidekiq).to receive(:redis) { |&block| block.call(redis) } }

  it "passes when Redis answers and a worker has beaten recently" do
    allow(Sidekiq::ProcessSet).to receive(:new).and_return(workers(5.minutes.ago, 5.seconds.ago))

    expect(probe.call).to be(true)
    expect(redis).to have_received(:call).with("PING")
  end

  it "fails when no worker is running" do
    allow(Sidekiq::ProcessSet).to receive(:new).and_return(workers)

    expect(probe.call).to be(false)
  end

  it "fails when every worker's heartbeat is stale" do
    allow(Sidekiq::ProcessSet).to receive(:new).and_return(workers(2.minutes.ago))

    expect(probe.call).to be(false)
  end

  it "raises when Redis is unreachable, which HealthCheck counts as a fail" do
    allow(Sidekiq).to receive(:redis).and_raise(RedisClient::CannotConnectError)

    expect { probe.call }.to raise_error(RedisClient::CannotConnectError)
  end
end
