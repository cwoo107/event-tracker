require "rails_helper"

# Inbound/return legs and event-to-event chaining: HQ -> E1 -> E2 -> HQ.
RSpec.describe Event, "drive legs", type: :model do
  let(:factory) { RGeo::Geographic.spherical_factory(srid: 4326) }
  let(:account) { create(:account) } # office in Concord (-122.0247, 38.0116)
  let(:hq) { account.office_location }
  let(:san_jose) { factory.point(-121.8863, 37.3382) }
  let(:livermore) { factory.point(-121.7680, 37.6819) }
  let(:day) { 1.week.from_now.to_date }

  # [origin lng, destination lng] => [meters, seconds]. Distinct numbers per
  # leg so sums prove exactly which legs were counted.
  let(:legs) do
    {
      [ hq.x, san_jose.x ] => [ 80_000, 3600 ],
      [ san_jose.x, livermore.x ] => [ 50_000, 2400 ],
      [ livermore.x, hq.x ] => [ 40_000, 1800 ],
      [ san_jose.x, hq.x ] => [ 81_000, 3700 ],
      [ hq.x, livermore.x ] => [ 39_000, 1700 ]
    }
  end

  before do
    allow(Geocoding::DriveRoute).to receive(:new) do |origin:, destination:, **|
      meters, seconds = legs.fetch([ origin.x, destination.x ])
      geometry = { "type" => "LineString", "coordinates" => [ [ origin.x, origin.y ], [ destination.x, destination.y ] ] }
      instance_double(Geocoding::DriveRoute, found?: true, distance_meters: meters, duration_seconds: seconds, geometry: geometry)
    end
  end

  def event_at(location, hour, **attrs)
    create(:event, account: account, location: location,
                   starts_at: day.in_time_zone.change(hour: hour), ends_at: day.in_time_zone.change(hour: hour + 2), **attrs)
  end

  def refresh_all(*events)
    events.each { |event| event.reload.refresh_drive_time! }
    events.each(&:reload)
  end

  describe "#refresh_drive_time!" do
    it "routes an unchained event HQ -> event -> HQ, the return departing when teardown ends" do
      event = event_at(san_jose, 9)

      refresh_all(event)

      expect(Geocoding::DriveRoute).to have_received(:new)
        .with(origin: hq, destination: san_jose, arrive_by: event.starts_at - Event::DRIVE_ARRIVAL_BUFFER)
      expect(Geocoding::DriveRoute).to have_received(:new)
        .with(origin: san_jose, destination: hq, depart_at: event.teardown_ends_at)
      expect([ event.drive_distance_meters, event.return_drive_distance_meters ]).to eq([ 80_000, 81_000 ])
      expect(event.total_drive_time_minutes).to eq(((3600 + 3700) / 60.0).round)
    end

    it "chains HQ -> E1 -> E2 -> HQ without double counting" do
      morning = event_at(san_jose, 9)
      afternoon = event_at(livermore, 14, previous_event: morning)

      refresh_all(morning, afternoon)

      expect(morning.drive_distance_meters).to eq(80_000)
      expect(morning.return_drive_distance_meters).to be_nil
      expect(morning.return_drive_route_geometry).to be_nil
      expect(afternoon.drive_distance_meters).to eq(50_000)
      expect(afternoon.return_drive_distance_meters).to eq(40_000)
      expect(morning.trip.total_drive_distance_miles).to eq(((80_000 + 50_000 + 40_000) / 1609.344).round(1))
      expect(afternoon.trip.total_drive_time_minutes).to eq(((3600 + 2400 + 1800) / 60.0).round)
    end

    it "clears a stale return leg once a later event chains on" do
      morning = event_at(san_jose, 9)
      refresh_all(morning)
      expect(morning.return_drive_distance_meters).to eq(81_000)

      event_at(livermore, 14, previous_event: morning)
      refresh_all(morning)

      expect(morning.return_drive_distance_meters).to be_nil
    end

    it "restores the return leg and routes from HQ again when the chain is cleared" do
      morning = event_at(san_jose, 9)
      afternoon = event_at(livermore, 14, previous_event: morning)
      refresh_all(morning, afternoon)

      afternoon.update!(previous_event: nil)
      refresh_all(*Event.where(id: afternoon.drive_refresh_event_ids))

      expect(morning.reload.return_drive_distance_meters).to eq(81_000)
      expect(afternoon.reload.drive_distance_meters).to eq(39_000)
    end

    it "treats a cancelled previous event as a drive from HQ" do
      morning = event_at(san_jose, 9, status: :cancelled)
      afternoon = event_at(livermore, 14, previous_event: morning)

      refresh_all(afternoon)

      expect(afternoon.drive_origin_name).to eq("Headquarters")
      expect(afternoon.drive_distance_meters).to eq(39_000)
    end

    it "gives the previous event its return leg back when the next event is cancelled" do
      morning = event_at(san_jose, 9)
      afternoon = event_at(livermore, 14, previous_event: morning)
      refresh_all(morning, afternoon)

      afternoon.update!(status: :cancelled)
      refresh_all(morning)

      expect(morning.returns_to_headquarters?).to be(true)
      expect(morning.return_drive_distance_meters).to eq(81_000)
    end

    it "leaves a leg unchanged when Mapbox can't route it" do
      event = event_at(san_jose, 9, return_drive_distance_meters: 12_345)
      allow(Geocoding::DriveRoute).to receive(:new).and_return(instance_double(Geocoding::DriveRoute, found?: false))

      refresh_all(event)

      expect(event.return_drive_distance_meters).to eq(12_345)
    end

    it "does nothing for a cancelled event" do
      event = event_at(san_jose, 9, status: :cancelled)

      event.refresh_drive_time!

      expect(Geocoding::DriveRoute).not_to have_received(:new)
    end
  end

  describe "#drive_refresh_event_ids" do
    it "covers the event, its old and new previous events, and the events chained after it" do
      first = event_at(san_jose, 8)
      second = event_at(san_jose, 10)
      event = event_at(livermore, 13, previous_event: first)
      later = event_at(livermore, 17, previous_event: event)

      event.update!(previous_event: second)

      expect(event.drive_refresh_event_ids).to contain_exactly(event.id, first.id, second.id, later.id)
    end

    it "includes the previous event on create" do
      first = event_at(san_jose, 8)
      event = event_at(livermore, 13, previous_event: first)

      expect(event.drive_refresh_event_ids).to contain_exactly(event.id, first.id)
    end
  end

  describe "#saved_change_to_drive_inputs?" do
    let(:event) { event_at(san_jose, 9) }

    it "is true after a change to location, times, teardown, chaining, or status" do
      [ { location: livermore }, { starts_at: event.starts_at + 1.hour }, { ends_at: event.ends_at + 1.hour },
        { teardown_minutes: 45 }, { previous_event: event_at(san_jose, 6) }, { status: :cancelled } ].each do |change|
        event.reload.update!(change)
        expect(event.saved_change_to_drive_inputs?).to be(true), "expected #{change.keys.first} to count"
      end
    end

    it "is false after an unrelated change" do
      event.update!(title: "Renamed")

      expect(event.saved_change_to_drive_inputs?).to be(false)
    end
  end

  describe "validation" do
    it "won't chain two events onto the same previous event" do
      morning = event_at(san_jose, 9)
      event_at(livermore, 14, previous_event: morning, title: "Livermore Fair")

      other = build(:event, account: account, starts_at: day.in_time_zone.change(hour: 16),
                            ends_at: day.in_time_zone.change(hour: 17), previous_event: morning)

      expect(other).not_to be_valid
      expect(other.errors[:previous_event]).to include("already continues to Livermore Fair")
    end

    it "allows it once the existing continuation is cancelled" do
      morning = event_at(san_jose, 9)
      event_at(livermore, 14, previous_event: morning, status: :cancelled)

      other = build(:event, account: account, starts_at: day.in_time_zone.change(hour: 16),
                            ends_at: day.in_time_zone.change(hour: 17), previous_event: morning)

      expect(other).to be_valid
    end

    it "won't reinstate a cancelled continuation once another event continues the trip" do
      morning = event_at(san_jose, 9)
      cancelled = event_at(livermore, 14, previous_event: morning, status: :cancelled)
      event_at(livermore, 16, previous_event: morning, title: "Livermore Fair")

      expect(cancelled.update(status: :unassigned)).to be(false)
      expect(cancelled.errors[:previous_event]).to include("already continues to Livermore Fair")
    end

    # Otherwise A.previous = B, B.previous = A becomes possible: move the
    # earlier event after its continuation, then chain it onto that one.
    it "won't move an event to start at or after an event continuing from it" do
      morning = event_at(san_jose, 9)
      event_at(livermore, 14, previous_event: morning, title: "Livermore Fair")

      expect(morning.update(starts_at: day.in_time_zone.change(hour: 15), ends_at: day.in_time_zone.change(hour: 16))).to be(false)
      expect(morning.errors[:starts_at]).to include("must be before Livermore Fair, which continues from this event")
    end

    it "still lets the earlier event move within its slot" do
      morning = event_at(san_jose, 9)
      event_at(livermore, 14, previous_event: morning)

      expect(morning.update(starts_at: day.in_time_zone.change(hour: 8))).to be(true)
    end
  end

  describe "destroying a chained event" do
    include ActiveJob::TestHelper

    it "enqueues a refresh for its former neighbours" do
      first = event_at(san_jose, 8)
      middle = event_at(livermore, 11, previous_event: first)
      last = event_at(san_jose, 15, previous_event: middle)

      expect { middle.destroy! }
        .to have_enqueued_job(RefreshDriveTimeJob).with(first.id)
        .and have_enqueued_job(RefreshDriveTimeJob).with(last.id)
      expect(last.reload.previous_event_id).to be_nil
    end
  end

  describe "leg readers" do
    it "reports the longest single leg" do
      event = build(:event, drive_time_seconds: 600, drive_distance_meters: 16_093,
                            return_drive_time_seconds: 3600, return_drive_distance_meters: 160_934)

      expect(event.longest_leg_drive_minutes).to eq(60)
      expect(event.longest_leg_distance_miles).to eq(100.0)
    end

    it "is nil with no legs" do
      expect(build(:event).longest_leg_drive_minutes).to be_nil
    end

    it "derives departure from the inbound leg and return from the return leg" do
      event = build(:event, starts_at: Time.zone.parse("2026-08-10 10:00"), ends_at: Time.zone.parse("2026-08-10 12:00"),
                            prep_minutes: 30, teardown_minutes: 30, drive_time_seconds: 3600, return_drive_time_seconds: 5400)

      expect(event.implied_departure_time).to eq(Time.zone.parse("2026-08-10 08:30"))
      expect(event.implied_return_time).to eq(Time.zone.parse("2026-08-10 14:00"))
    end

    it "names the origin and routes Google Maps from the previous event when chained" do
      morning = event_at(san_jose, 9, title: "San Jose Expo")
      afternoon = event_at(livermore, 14, previous_event: morning)

      expect(afternoon.drive_origin_name).to eq("San Jose Expo")
      expect(afternoon.google_maps_directions_url).to include("origin=#{CGI.escape("#{san_jose.y},#{san_jose.x}")}")
      expect(morning.continuing_event).to eq(afternoon)
      expect(morning.returns_to_headquarters?).to be(false)
    end
  end

  describe "#drive_origin_candidates" do
    it "offers earlier, non-cancelled same-day events once a start time is set" do
      earlier = event_at(san_jose, 8)
      event_at(san_jose, 7, status: :cancelled)
      event_at(san_jose, 18)
      create(:event, account: account, starts_at: day.in_time_zone.change(hour: 8) - 1.day, ends_at: day.in_time_zone.change(hour: 9) - 1.day)
      create(:event, starts_at: day.in_time_zone.change(hour: 8), ends_at: day.in_time_zone.change(hour: 9)) # other account
      event = event_at(livermore, 13)

      expect(event.drive_origin_candidates).to eq([ earlier ])
    end

    it "offers upcoming events when no date is set yet" do
      upcoming = event_at(san_jose, 8)
      create(:event, account: account, starts_at: 3.days.ago, ends_at: 3.days.ago + 1.hour)

      expect(account.events.new.drive_origin_candidates).to eq([ upcoming ])
    end

    it "always includes the current previous event" do
      earlier = event_at(san_jose, 8)
      event = event_at(livermore, 13, previous_event: earlier)
      event.starts_at = event.starts_at + 1.day

      expect(event.drive_origin_candidates).to include(earlier)
    end
  end
end

RSpec.describe Trip, type: :model do
  let(:account) { create(:account) }
  let(:day) { 1.week.from_now.to_date }

  def event_at(hour, **attrs)
    create(:event, account: account, starts_at: day.in_time_zone.change(hour: hour),
                   ends_at: day.in_time_zone.change(hour: hour + 1), prep_minutes: 0, teardown_minutes: 0, **attrs)
  end

  let!(:first) { event_at(8, drive_time_seconds: 3600, drive_distance_meters: 1000, drive_route_geometry: { "type" => "LineString", "coordinates" => [ [ 0, 0 ], [ 1, 1 ] ] }) }
  let!(:second) { event_at(11, previous_event: first, drive_time_seconds: 1200, drive_distance_meters: 500) }
  let!(:third) do
    event_at(14, previous_event: second, drive_time_seconds: 600, drive_distance_meters: 250,
                 return_drive_time_seconds: 4800, return_drive_distance_meters: 2000,
                 return_drive_route_geometry: { "type" => "LineString", "coordinates" => [ [ 2, 2 ], [ 0, 0 ] ] })
  end

  it "orders the chain from any stop" do
    expect(second.trip.events).to eq([ first, second, third ])
    expect(third.trip.events).to eq([ first, second, third ])
    expect(second.trip).to be_chained
  end

  it "leaves HQ before the first stop and returns after the last" do
    expect(second.trip.departure_time).to eq(day.in_time_zone.change(hour: 7))
    expect(second.trip.return_time).to eq(day.in_time_zone.change(hour: 16, min: 20))
  end

  it "totals every leg once" do
    expect(first.trip.total_drive_time_minutes).to eq(60 + 20 + 10 + 80)
    expect(first.trip.total_drive_distance_miles).to eq((3750 / 1609.344).round(1))
  end

  it "builds the map's FeatureCollection, flagging the selected event's legs" do
    geojson = first.trip.route_geojson

    expect(geojson["type"]).to eq("FeatureCollection")
    expect(geojson["features"].map { |f| f["properties"] }).to eq([
      { "leg" => "inbound", "current" => true },
      { "leg" => "return", "current" => false }
    ])
  end

  it "survives a corrupt cyclic chain" do
    first.update_column(:previous_event_id, third.id)

    expect(second.trip.events.size).to be <= Trip::MAX_EVENTS * 2
    expect(second.trip.events.map(&:id).uniq.size).to eq(second.trip.events.size)
  end

  it "is a single stop when unchained" do
    solo = event_at(18)

    expect(solo.trip.events).to eq([ solo ])
    expect(solo.trip.total_drive_time_minutes).to be_nil
    expect(solo.trip).not_to be_chained
  end
end
