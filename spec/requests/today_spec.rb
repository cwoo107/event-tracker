require "rails_helper"

RSpec.describe "Today", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:ios_app) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  let(:android_app) { { "User-Agent" => "Ruby Native Android/1.0/1 Android/16/BP2A RubyNative/0.21.4" } }

  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account, name: "Avery Quinn") }
  let(:liaison) { create(:liaison, account: account, user: create(:user, :liaison_role, account: account, name: "Dana Ruiz")) }

  # 17:00 UTC on Wednesday, March 10 2027 is 09:00 that morning in Pacific
  # time, where the app's wall-clock event times live.
  around { |example| travel_to(Time.utc(2027, 3, 10, 17, 0)) { example.run } }

  def at(day, hour)
    Time.zone.local(2027, 3, day, hour)
  end

  def event_at(day, hour, title:, host: nil, account: self.account, **attributes)
    create(:event, account: account, title: title, starts_at: at(day, hour), ends_at: at(day, hour) + 2.hours, **attributes)
      .tap { |event| event.assign_to!(host, by: admin) if host }
  end

  it "asks a signed-out visitor to sign in" do
    get today_path

    expect(response).to redirect_to(new_session_path)
  end

  context "as a liaison" do
    before { sign_in_as(liaison.user) }

    it "leads with the next event to host, and the rest of the week by day" do
      event_at(10, 11, title: "Woodland Ag Day", host: liaison, venue_name: "Yolo Fairgrounds", city: "Woodland",
                       requester_name: "Pat Lee", requester_phone: "(530) 555-0100", estimated_attendees: 1200,
                       drive_time_seconds: 42 * 60)
      event_at(12, 10, title: "Friday Safety Talk", host: liaison)
      event_at(16, 10, title: "Next Week Expo", host: liaison)

      get today_path

      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include("Wednesday, March 10", "Good morning, Dana", "You&#39;re hosting 1 event today")
      expect(body).to include("Woodland Ag Day", "Yolo Fairgrounds", "Today | on site in 1h 30m", "1,200 expected")
      expect(body).to include("Leave by", "09:48", "42m from HQ")
      expect(body).to include('href="tel:5305550100"', "Pat Lee")
      expect(body).to include("https://www.google.com/maps/dir/?api=1&amp;destination=38.5816%2C-121.4944")
      expect(body).to include("This week", "Fri, Mar 12", "Friday Safety Talk", "Coming up", "Tue, Mar 16", "Next Week Expo")
      expect(body).not_to include("Across the team")
    end

    it "keeps a completed event out of the next-up card, whose header stays brand green" do
      event_at(10, 8, title: "Wrapped Early", host: liaison).update!(status: :completed)
      event_at(10, 13, title: "Afternoon Fair", host: liaison)

      get today_path

      header = Nokogiri::HTML(response.body).at_css("article[aria-labelledby='next-up-title'] > a")
      expect(header.at_css("#next-up-title").text).to eq("Afternoon Fair")
      expect(header["class"]).to include("bg-brand-700", "text-white")
    end

    it "shows materials progress and co-hosts on the next event" do
      event = event_at(10, 13, title: "Co-hosted Fair", host: liaison)
      event.assign_to!(create(:liaison, account: account, user: create(:user, :liaison_role, account: account, name: "Sam Ortiz")), by: admin)
      2.times { |i| create(:event_material_item, event: event, checked: i.zero?, material_item: create(:material_item, account: account)) }

      get today_path

      expect(response.body).to include("With Sam Ortiz", "1 of 2 packed")
    end

    it "is calm when nothing is scheduled" do
      get today_path

      expect(response.body).to include("Your schedule is clear for the next 30 days.", "Nothing to host today")
    end

    it "mentions time off covering today" do
      create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2027, 3, 8), ends_on: Date.new(2027, 3, 15))

      get today_path

      expect(response.body).to include("You're on time off through Mon, Mar 15.")
    end

    it "never shows another account's events" do
      other = create(:account)
      event_at(10, 11, title: "Elsewhere Event", account: other, host: create(:liaison, account: other))

      get today_path

      expect(response.body).not_to include("Elsewhere Event")
    end

    context "in the iOS app" do
      it "adds the native navbar with a new-event button and opens Apple Maps" do
        event_at(10, 11, title: "Woodland Ag Day", host: liaison)

        get today_path, headers: ios_app

        expect(response.body).to include('data-native-navbar="Today"', 'data-native-icon="plus"',
                                          %(data-native-href="#{new_event_path}"))
        expect(response.body).to include("maps://?daddr=38.5816%2C-121.4944&amp;dirflg=d", 'data-native-haptic="impact"')
        expect(response.body).not_to include('target="_blank"')
      end
    end

    context "in the Android app" do
      it "uses the Material icon and the geo intent" do
        event_at(10, 11, title: "Woodland Ag Day", host: liaison)

        get today_path, headers: android_app

        expect(response.body).to include('data-native-icon="add"', "geo:0,0?q=38.5816,-121.4944(Woodland%20Ag%20Day)")
      end
    end
  end

  context "as a coordinator" do
    let(:coordinator) { create(:user, :coordinator, account: account, name: "Chris Park") }

    before { sign_in_as(coordinator) }

    it "gives an operations glance across the account" do
      event_at(1, 10, title: "Stale Request")
      event_at(11, 10, title: "Urgent Request", city: "Davis")
      event_at(10, 13, title: "Team Event Today", host: liaison)
      event_at(11, 9, title: "Team Event Tomorrow", host: liaison)
      event_at(13, 10, title: "Big Crowd Day", host: liaison, estimated_attendees: 900)

      get today_path

      body = response.body
      expect(body).to include("Good morning, Chris", "2 requests awaiting assignment", "Across the team")
      expect(body).to include("Urgent Request", "Tomorrow | 10:00\u201312:00 | Davis", "1 more request on the Requests screen")
      expect(body).to include("Big Crowd Day", "Needs a 2nd host")
      expect(body).to include("Team Event Today", "Team Event Tomorrow", "Dana")
      expect(body).to include(%(href="#{requests_path}"))
      expect(body).not_to include("Your schedule")
    end

    it "says so when everything upcoming is staffed and the team is quiet" do
      get today_path

      expect(response.body).to include("0 requests awaiting assignment", "Every upcoming event has a host.",
                                       "Nothing on the team calendar today.")
    end

    it "adds their own schedule when they host too" do
      event_at(10, 14, title: "Coordinator Hosted", host: coordinator)

      get today_path, headers: ios_app

      body = response.body
      expect(body).to include("Your schedule", "Coordinator Hosted", "Across the team", "You&#39;re hosting 1 event today")
      expect(body.index("Your schedule")).to be < body.index("Across the team")
    end

    it "doesn't grow its query count with the number of events (no N+1)" do
      count_queries = lambda do
        queries = 0
        counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get today_path }
        queries
      end
      add_events = lambda do |n|
        n.times do |i|
          hosted = event_at(10, 8 + i, title: "Hosted #{i}", host: coordinator)
          hosted.assign_to!(create(:liaison, account: account), by: admin)
          create(:event_material_item, event: hosted, material_item: create(:material_item, account: account))
          event_at(11, 8 + i, title: "Team #{i}", host: create(:liaison, account: account))
          event_at(12, 8 + i, title: "Request #{i}")
          event_at(13, 8 + i, title: "Crowd #{i}", host: create(:liaison, account: account), estimated_attendees: 900)
        end
      end

      add_events.call(1)
      baseline = count_queries.call
      add_events.call(3)

      expect(count_queries.call).to eq(baseline)
    end
  end

  context "as an admin" do
    before { sign_in_as(admin) }

    it "gets the operations glance too" do
      get today_path

      expect(response.body).to include("Good morning, Avery", "Across the team")
    end
  end
end
