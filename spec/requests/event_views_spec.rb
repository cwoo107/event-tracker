require "rails_helper"

RSpec.describe "Event map and table views", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let!(:hosted) do
    create(:event, account: account, title: "Hosted Expo", city: "Woodland", county: "Yolo", estimated_attendees: 1200,
                   drive_distance_meters: 80_467, return_drive_distance_meters: 80_467,
                   drive_time_seconds: 3600, return_drive_time_seconds: 3900)
      .tap { |event| event.assign_to!(liaison, by: admin) }
  end
  let!(:open_event) { create(:event, account: account, title: "Open Fair") }

  before { sign_in_as(admin) }

  def map_event_ids
    json = Nokogiri::HTML(response.body).at_css("[data-map-events]")["data-map-events"]
    JSON.parse(json).map { |marker| marker["id"] }
  end

  describe "GET /events (table)" do
    it "lists upcoming events with hosts, status, attendance, and round-trip drive" do
      get events_path

      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include("Hosted Expo", hosted.reference_code, "Open Fair", "Yolo County")
      expect(body).to include(liaison.name, liaison.color, "1,200")
      expect(body).to include("100mi | 2h 5m")
      expect(body).to include(%(href="#{event_path(hosted)}"))
      expect(body).to include(%(formaction="#{map_path}"))
    end

    it "filters by liaison, and by unassigned" do
      get events_path(liaison: liaison.id)
      expect(response.body).to include("Hosted Expo")
      expect(response.body).not_to include("Open Fair")

      get events_path(liaison: "unassigned")
      expect(response.body).to include("Open Fair")
      expect(response.body).not_to include("Hosted Expo")
    end

    it "filters by status, type, and search" do
      get events_path(status: "assigned")
      expect(response.body).to include("Hosted Expo")
      expect(response.body).not_to include("Open Fair")

      get events_path(type: open_event.event_type_id)
      expect(response.body).to include("Open Fair")
      expect(response.body).not_to include("Hosted Expo")

      get events_path(q: "woodland")
      expect(response.body).to include("Hosted Expo")
      expect(response.body).not_to include("Open Fair")
    end

    it "shows upcoming events by default and past ones on request" do
      past = create(:event, account: account, title: "Last Year Gala", starts_at: 1.year.ago, ends_at: 1.year.ago + 2.hours)

      get events_path
      expect(response.body).not_to include(past.title)

      get events_path(when: "past")
      expect(response.body).to include(past.title)
      expect(response.body).not_to include("Open Fair")
    end

    it "shows an empty state when nothing matches" do
      get events_path(q: "no such event")

      expect(response.body).to include("No events match these filters.")
    end

    it "never shows another account's events" do
      create(:event, title: "Someone Else's Event")

      get events_path

      expect(response.body).not_to include("Someone Else&#39;s Event")
    end
  end

  describe "query count" do
    def queries_for(path)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get path }
      count
    end

    def create_co_hosted_event
      coordinator = create(:user, :coordinator, account: account)
      create(:event, account: account).tap do |event|
        event.assign_to!(create(:liaison, account: account), by: admin)
        event.assign_to!(coordinator, by: admin)
      end
    end

    it "doesn't grow with the number of events (no N+1)" do
      create_co_hosted_event
      baseline = { table: queries_for(events_path), map: queries_for(map_path) }

      3.times { create_co_hosted_event }

      expect(queries_for(events_path)).to eq(baseline[:table])
      expect(queries_for(map_path)).to eq(baseline[:map])
    end
  end

  describe "GET /map" do
    it "filters the sidebar lists and the map markers by liaison" do
      get map_path(liaison: liaison.id)

      expect(response.body).to include("Hosted Expo")
      expect(response.body).not_to include("Open Fair")
      expect(map_event_ids).to eq([ hosted.id ])
      expect(response.body).to include(%(formaction="#{events_path}"))
    end

    it "offers active liaisons in the liaison filter, with the current one selected" do
      get map_path(liaison: liaison.id)

      expect(response.body).to include(%(<option selected="selected" value="#{liaison.id}">#{liaison.name}</option>))
      expect(response.body).to include("Unassigned")
    end

    it "ignores table-only filters carried over by the view toggle" do
      create(:event, account: account, title: "Past Picnic", starts_at: 1.month.ago, ends_at: 1.month.ago + 1.hour)

      get map_path(status: "assigned", when: "upcoming")

      expect(map_event_ids).to include(hosted.id, open_event.id)
      expect(response.body).to include("Past Picnic")
    end

    it "selects the event passed as event_id" do
      get map_path(event_id: hosted.id)

      expect(response.body).to include(%(data-mapbox-selected-id-value="#{hosted.id}"))
    end

    it "keeps the search and type filters working" do
      get map_path(q: "open", type: open_event.event_type_id)

      expect(map_event_ids).to eq([ open_event.id ])
    end
  end
end
