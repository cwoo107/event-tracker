require "rails_helper"

RSpec.describe RefreshDriveTimeJob, type: :job do
  it "calls refresh_drive_time! on the event" do
    event = instance_double(Event)
    allow(Event).to receive(:find_by).with(id: 42).and_return(event)
    expect(event).to receive(:refresh_drive_time!)

    described_class.perform_now(42)
  end

  it "is idempotent - re-running it leaves the same legs" do
    event = create(:event)
    route = instance_double(Geocoding::DriveRoute, found?: true, distance_meters: 1000, duration_seconds: 600, geometry: nil)
    allow(Geocoding::DriveRoute).to receive(:new).and_return(route)

    2.times { described_class.perform_now(event.id) }

    expect(event.reload.attributes.values_at("drive_time_seconds", "return_drive_time_seconds")).to eq([ 600, 600 ])
  end

  it "does nothing when the event no longer exists" do
    allow(Event).to receive(:find_by).with(id: -1).and_return(nil)

    expect { described_class.perform_now(-1) }.not_to raise_error
  end
end
