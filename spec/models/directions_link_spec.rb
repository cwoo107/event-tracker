require "rails_helper"

RSpec.describe DirectionsLink do
  # Sacramento, per the event factory.
  let(:event) { build(:event, title: "Ag Field Day") }

  it "opens Apple Maps driving directions on iOS" do
    expect(described_class.new(event, platform: "ios").url)
      .to eq("maps://?daddr=38.5816%2C-121.4944&dirflg=d")
  end

  it "opens the Android maps intent on a labelled pin" do
    expect(described_class.new(event, platform: "android").url)
      .to eq("geo:0,0?q=38.5816,-121.4944(Ag%20Field%20Day)")
  end

  it "uses Google Maps directions from wherever the person is on the web" do
    url = described_class.new(event).url

    expect(url).to eq("https://www.google.com/maps/dir/?api=1&destination=38.5816%2C-121.4944&travelmode=driving")
    expect(url).not_to include("origin")
  end
end
