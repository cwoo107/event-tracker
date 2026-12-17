require "rails_helper"

# Every consumer of drive figures reads round-trip totals (inbound plus
# return to HQ) for load/mileage, and the longest single leg for
# "how far out" thresholds - see Event#refresh_drive_time! and Trip.
RSpec.describe "Drive totals", type: :model do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:day) { Date.current.beginning_of_month }

  def assigned_event(hour, **legs)
    event = create(:event, account: account, starts_at: day.in_time_zone.change(hour: hour),
                           ends_at: day.in_time_zone.change(hour: hour + 1), **legs)
    event.assign_to!(liaison, by: admin)
    event
  end

  describe "Liaison#drive_hours and #miles" do
    it "sums inbound plus return legs, counting a missing return as zero" do
      first = assigned_event(8, drive_time_seconds: 3600, drive_distance_meters: 80_000)
      assigned_event(12, previous_event: first, drive_time_seconds: 1800, drive_distance_meters: 40_000,
                         return_drive_time_seconds: 5400, return_drive_distance_meters: 90_000)
      range = day.beginning_of_day..day.end_of_day

      expect(liaison.drive_hours(range)).to eq(3.0)
      expect(liaison.miles(range)).to be_within(0.001).of(210_000 / 1609.344)
    end
  end

  describe "DashboardReport#average_drive_minutes" do
    it "averages each event's inbound plus return" do
      assigned_event(8, drive_time_seconds: 3600, return_drive_time_seconds: 3600) # 120m
      assigned_event(12, drive_time_seconds: 1800) # 30m, trip continues elsewhere
      assigned_event(16) # not calculated - ignored

      report = DashboardReport.new(account: account, range: "fy", reference_date: day.end_of_month)

      expect(report.average_drive_minutes).to eq(75)
    end
  end

  describe "long-haul and overnight thresholds" do
    let(:far_on_the_way_home) do
      build(:event, drive_time_seconds: 20.minutes.to_i, drive_distance_meters: (10 * 1609.344).round,
                    return_drive_time_seconds: 4.hours.to_i, return_drive_distance_meters: (200 * 1609.344).round)
    end

    it "flags an overnight when the long leg is the drive home" do
      violation = Scoring::Rules::OvernightApproval.new(far_on_the_way_home, liaison, threshold_hours: 3).violation

      expect(violation).to include("240 min")
    end

    it "treats events as long-haul when their return leg is long" do
      assigned_event(9, return_drive_distance_meters: (200 * 1609.344).round)
      far_on_the_way_home.starts_at = day.in_time_zone.change(hour: 9) + 1.day
      far_on_the_way_home.ends_at = far_on_the_way_home.starts_at + 1.hour

      violation = Scoring::Rules::NoConsecutiveLongHaul.new(far_on_the_way_home, liaison, threshold_miles: 150).violation

      expect(violation).to include("long-haul (150mi+)")
    end

    it "lets a load hold's max drive apply to the longest leg" do
      hold = LiaisonLoadHold.new(liaison: liaison, ends_on: 1.month.from_now, max_drive_minutes: 90)

      expect(hold.blocks?(far_on_the_way_home)).to be(true)
    end
  end

  describe "departure/return window for a chained trip" do
    it "checks when the liaison leaves HQ for the first stop and gets back from the last" do
      first = create(:event, account: account, starts_at: Time.zone.parse("2026-08-12 07:00"), ends_at: Time.zone.parse("2026-08-12 09:00"),
                             prep_minutes: 30, teardown_minutes: 0, drive_time_seconds: 2.hours.to_i)
      second = create(:event, account: account, previous_event: first, prep_minutes: 0, teardown_minutes: 0,
                              starts_at: Time.zone.parse("2026-08-12 18:00"), ends_at: Time.zone.parse("2026-08-12 20:00"),
                              drive_time_seconds: 30.minutes.to_i, return_drive_time_seconds: 2.hours.to_i)

      violation = Scoring::Rules::DepartureReturnWindow.new(second, liaison, earliest_departure_minutes: 360,
                                                                              latest_return_minutes: 1260).violation

      expect(violation).to include("earliest-departure") # leaves HQ 04:30 for the first stop
      expect(violation).to include("latest-return") # back at 22:00 from the last
      expect(Scoring::Criteria::HoursOfDay.new(second).score).to eq(0.0)
    end
  end
end
