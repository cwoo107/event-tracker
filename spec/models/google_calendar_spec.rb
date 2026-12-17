require "rails_helper"

RSpec.describe GoogleCalendar do
  describe ".configured?" do
    it "needs both the client id and secret" do
      allow(AppCredentials).to receive_messages(google_client_id: "id", google_client_secret: nil)
      expect(described_class).not_to be_configured

      allow(AppCredentials).to receive(:google_client_secret).and_return("secret")
      expect(described_class).to be_configured
    end
  end

  describe "time translation" do
    it "treats app times as wall-clock in the calendar zone (Pacific by default)" do
      wall_clock = Time.zone.local(2027, 1, 15, 10, 0)

      google_time = described_class.to_google_time(wall_clock)

      expect(google_time.hour).to eq(10)
      expect(google_time.offset).to eq(Rational(-8, 24))
      expect(described_class.from_google_time(google_time)).to eq(wall_clock)
    end

    it "converts an instant from another zone to Pacific wall-clock" do
      eastern_noon = DateTime.new(2027, 7, 1, 12, 0, 0, "-04:00")

      expect(described_class.from_google_time(eastern_noon)).to eq(Time.zone.local(2027, 7, 1, 9, 0))
    end

    it "honors GOOGLE_CALENDAR_TIME_ZONE" do
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("GOOGLE_CALENDAR_TIME_ZONE").and_return("Mountain Time (US & Canada)")

      expect(described_class.time_zone.name).to eq("Mountain Time (US & Canada)")
    end
  end
end
