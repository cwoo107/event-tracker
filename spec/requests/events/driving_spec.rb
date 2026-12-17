require "rails_helper"

RSpec.describe "Event driving", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:event_type) { create(:event_type, account: account) }
  let(:day) { 1.week.from_now.to_date }

  before { sign_in_as(admin) }

  def event_at(hour, **attrs)
    create(:event, account: account, starts_at: day.in_time_zone.change(hour: hour),
                   ends_at: day.in_time_zone.change(hour: hour + 2), **attrs)
  end

  describe "enqueuing drive refreshes" do
    it "refreshes a new event and the event it chains from" do
      morning = event_at(8)

      expect {
        post events_path, params: { event: {
          title: "Livermore Fair", event_type_id: event_type.id, previous_event_id: morning.id,
          starts_at: day.in_time_zone.change(hour: 14), ends_at: day.in_time_zone.change(hour: 16),
          prep_minutes: 30, teardown_minutes: 30, latitude: "37.6819", longitude: "-121.768", city: "Livermore"
        } }
      }.to have_enqueued_job(RefreshDriveTimeJob).exactly(2).times

      created = Event.find_by!(title: "Livermore Fair")
      expect(RefreshDriveTimeJob).to have_been_enqueued.with(morning.id)
      expect(RefreshDriveTimeJob).to have_been_enqueued.with(created.id)
    end

    it "refreshes old and new previous events when the chain changes" do
      first = event_at(6)
      second = event_at(9)
      event = event_at(14, previous_event: first)

      expect { patch event_path(event), params: { event: { previous_event_id: second.id } } }
        .to have_enqueued_job(RefreshDriveTimeJob).with(event.id)
        .and have_enqueued_job(RefreshDriveTimeJob).with(first.id)
        .and have_enqueued_job(RefreshDriveTimeJob).with(second.id)
    end

    it "refreshes the old previous event when the chain is cleared" do
      first = event_at(6)
      event = event_at(14, previous_event: first)

      expect { patch event_path(event), params: { event: { previous_event_id: "" } } }
        .to have_enqueued_job(RefreshDriveTimeJob).with(first.id)
      expect(event.reload.previous_event).to be_nil
    end

    it "refreshes the events chained after this one when its times change" do
      event = event_at(9)
      later = event_at(14, previous_event: event)

      expect { patch event_path(event), params: { event: { ends_at: day.in_time_zone.change(hour: 12) } } }
        .to have_enqueued_job(RefreshDriveTimeJob).with(event.id)
        .and have_enqueued_job(RefreshDriveTimeJob).with(later.id)
    end

    it "refreshes when teardown changes" do
      event = event_at(9)

      expect { patch event_path(event), params: { event: { teardown_minutes: 60 } } }
        .to have_enqueued_job(RefreshDriveTimeJob).with(event.id)
    end

    it "doesn't call Mapbox again for an unrelated edit" do
      event = event_at(9)

      expect { patch event_path(event), params: { event: { title: "Renamed" } } }
        .not_to have_enqueued_job(RefreshDriveTimeJob)
    end

    it "rejects chaining from a later event" do
      later = event_at(18)
      event = event_at(9)

      patch event_path(event), params: { event: { previous_event_id: later.id } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(event.reload.previous_event).to be_nil
    end
  end

  describe "the form" do
    it "offers Headquarters and upcoming events to drive from" do
      morning = event_at(8, title: "San Jose Expo", city: "San Jose")

      get new_event_path

      expect(response.body).to include("Driving from")
      expect(response.body).to include("Headquarters")
      expect(response.body).to include("San Jose Expo, San Jose")
      expect(response.body).to include(%(value="#{morning.id}"))
    end
  end

  describe "the detail panel" do
    it "shows the round trip for an unchained event" do
      event = event_at(9, drive_time_seconds: 3600, drive_distance_meters: 80_000,
                          return_drive_time_seconds: 3900, return_drive_distance_meters: 81_000)

      get event_path(event)

      expect(response.body).to include("From Headquarters")
      expect(response.body).to include("Back to HQ")
      expect(response.body).to include("2h 5m")
    end

    it "shows the origin event and where the trip continues" do
      morning = event_at(8, title: "San Jose Expo", drive_time_seconds: 3600)
      afternoon = event_at(14, title: "Livermore Fair", previous_event: morning, drive_time_seconds: 1500)

      get event_path(morning)
      expect(response.body).to include("Continues to")
      expect(response.body).to include("Livermore Fair")

      get event_path(afternoon)
      expect(response.body).to include("From San Jose Expo")
      expect(response.body).to include("whole trip")
    end

    it "draws the whole trip on the map" do
      morning = event_at(8, drive_route_geometry: { "type" => "LineString", "coordinates" => [ [ 0, 0 ], [ 1, 1 ] ] })
      afternoon = event_at(14, previous_event: morning,
                               return_drive_route_geometry: { "type" => "LineString", "coordinates" => [ [ 1, 1 ], [ 0, 0 ] ] })

      get event_path(afternoon)

      holder = Nokogiri::HTML(response.body).at_css("[data-route-geometry]")
      features = JSON.parse(holder["data-route-geometry"])["features"]
      expect(features.map { |f| f["properties"] }).to eq([
        { "leg" => "inbound", "current" => false }, { "leg" => "return", "current" => true }
      ])
    end
  end
end
