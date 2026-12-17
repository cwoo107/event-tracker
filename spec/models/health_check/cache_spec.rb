require "rails_helper"

RSpec.describe HealthCheck::Cache do
  it "passes when the store gives back what was written, and cleans up" do
    store = ActiveSupport::Cache::MemoryStore.new
    allow(store).to receive(:delete).and_call_original

    expect(described_class.new(store:).call).to be(true)
    expect(store).to have_received(:delete).with(/\Ahealth_check:/)
  end

  # The Redis store returns nil from a read when Redis is down, like this one.
  it "fails when the store doesn't give the value back" do
    expect(described_class.new(store: ActiveSupport::Cache::NullStore.new).call).to be(false)
  end

  it "names itself cache" do
    expect(described_class.new.name).to eq("cache")
  end
end
