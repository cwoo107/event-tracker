require "rails_helper"

RSpec.describe EventFilter do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:outreach) { create(:event_type, account: account, name: "Outreach") }
  let(:training) { create(:event_type, account: account, name: "Training") }

  def build_event(title, starts_at: 1.week.from_now.change(hour: 10), **attrs)
    create(:event, account: account, title: title, event_type: attrs.delete(:event_type) || outreach,
                   starts_at: starts_at, ends_at: starts_at + 2.hours, **attrs)
  end

  def filter(params = {})
    described_class.new(account: account, params: params)
  end

  describe "#events" do
    it "returns every event in the account by default and never another account's" do
      mine = build_event("Mine")
      create(:event, title: "Theirs")

      expect(filter.events).to contain_exactly(mine)
    end

    it "filters by event type" do
      outreach_event = build_event("Outreach day", event_type: outreach)
      build_event("Training day", event_type: training)

      expect(filter(type: outreach.id.to_s).events).to contain_exactly(outreach_event)
      expect(filter(type: "all").events.size).to eq(2)
    end

    it "searches title, city, county, requester, and reference code" do
      safety = build_event("811 Safety Day", city: "Woodland", county: "Yolo", requester_organization: "PG&E")
      other = build_event("Ag Expo", city: "Chico", county: "Butte")

      expect(filter(q: "safety").events).to contain_exactly(safety)
      expect(filter(q: "woodland").events).to contain_exactly(safety)
      expect(filter(q: "yolo").events).to contain_exactly(safety)
      expect(filter(q: "pg&e").events).to contain_exactly(safety)
      expect(filter(q: other.reference_code.downcase).events).to contain_exactly(other)
      expect(filter(q: "100%").events).to be_empty
    end

    describe "liaison" do
      let(:liaison) { create(:liaison, account: account) }
      let(:other_liaison) { create(:liaison, account: account) }
      let!(:hosted) { build_event("Hosted").tap { |e| e.assign_to!(liaison, by: admin) } }
      let!(:co_hosted) do
        build_event("Co-hosted").tap do |e|
          e.assign_to!(other_liaison, by: admin)
          e.assign_to!(liaison, by: admin)
        end
      end
      let!(:open_event) { build_event("Open") }
      let(:coordinator) { create(:user, :coordinator, account: account) }
      let!(:coordinator_hosted) { build_event("Coordinator hosted").tap { |e| e.assign_to!(coordinator, by: admin) } }

      it "returns events the liaison actively hosts, primary or secondary" do
        expect(filter(liaison: liaison.id.to_s).events).to contain_exactly(hosted, co_hosted)
      end

      it "still preloads every host of a matching event, not just the filtered one" do
        event = filter(liaison: liaison.id.to_s).events.find { |e| e == co_hosted }

        expect(event.active_assignments).to be_loaded
        expect(event.active_assignments.map(&:liaison)).to contain_exactly(liaison, other_liaison)
      end

      it "ignores a liaison's past, inactive assignments" do
        hosted.unassign!(by: admin)

        expect(filter(liaison: liaison.id.to_s).events).to contain_exactly(co_hosted)
      end

      it "returns events with no active host for unassigned" do
        expect(filter(liaison: "unassigned").events).to contain_exactly(open_event)
      end

      it "filters by a non-liaison host" do
        expect(filter(liaison: "user-#{coordinator.id}").events).to contain_exactly(coordinator_hosted)
      end

      it "lists active liaisons and non-liaison hosts as options" do
        create(:liaison, account: account, active: false)
        create(:assignment, :non_liaison_host, event: create(:event)) # another account's host

        expect(filter.liaisons).to contain_exactly(liaison, other_liaison)
        expect(filter.other_hosts).to contain_exactly(coordinator)
      end

      it "treats an unrecognized value as all, rather than matching liaison-less hosts" do
        expect(filter(liaison: "bogus").liaison).to eq("all")
        expect(filter(liaison: "bogus").events.size).to eq(4)
      end

      it "returns nothing for another account's liaison" do
        stranger = create(:liaison)

        expect(filter(liaison: stranger.id.to_s).events).to be_empty
      end

      it "combines with type and search" do
        training_event = build_event("Hosted training", event_type: training).tap { |e| e.assign_to!(liaison, by: admin) }

        expect(filter(liaison: liaison.id.to_s, type: training.id.to_s).events).to contain_exactly(training_event)
        expect(filter(liaison: liaison.id.to_s, q: "co-hosted").events).to contain_exactly(co_hosted)
      end
    end

    it "filters by status" do
      open_event = build_event("Open")
      done = build_event("Done", status: :completed)

      expect(filter(status: "completed").events).to contain_exactly(done)
      expect(filter(status: "unassigned").events).to contain_exactly(open_event)
      expect(filter(status: "nonsense").status).to eq("all")
    end

    it "filters by timeframe, keeping today's earlier events in upcoming" do
      past = build_event("Last month", starts_at: 1.month.ago)
      earlier_today = build_event("This morning", starts_at: Time.current.beginning_of_day + 1.minute)
      future = build_event("Next week")

      expect(filter(when: "upcoming").events).to contain_exactly(earlier_today, future)
      expect(filter(when: "past").events).to contain_exactly(past)
      expect(filter(when: "all").events.size).to eq(3)
      expect(filter.events.size).to eq(3)
      expect(described_class.new(account: account, default_timeframe: "upcoming").timeframe).to eq("upcoming")
    end
  end

  describe "sorting and pagination" do
    it "sorts by date ascending by default, descending for past, and honors dir" do
      later = build_event("Later", starts_at: 2.weeks.from_now)
      sooner = build_event("Sooner", starts_at: 1.week.from_now)

      expect(filter.sorted_events).to eq([ sooner, later ])
      expect(filter(dir: "desc").sorted_events).to eq([ later, sooner ])
      expect(filter(when: "past").direction).to eq("desc")
    end

    it "pages through events" do
      stub_const("EventFilter::PER_PAGE", 2)
      events = 3.times.map { |i| build_event("Event #{i}", starts_at: (i + 1).days.from_now) }

      first_page = filter
      expect(first_page.paginated_events).to eq(events.first(2))
      expect(first_page.next_page).to eq(2)
      expect(first_page.previous_page).to be_nil
      expect([ first_page.first_position, first_page.last_position, first_page.total_count ]).to eq([ 1, 2, 3 ])

      second_page = filter(page: "2")
      expect(second_page.paginated_events).to eq([ events.last ])
      expect(second_page.next_page).to be_nil
      expect(second_page.previous_page).to eq(1)
    end

    it "clamps an absurd page number from the URL instead of overflowing the OFFSET" do
      build_event("Only one")

      expect(filter(page: "99999999999999999999999").paginated_events.to_a).to eq([])
      expect(filter(page: "-3").page).to eq(1)
    end
  end

  describe "#to_params" do
    it "keeps only non-default values" do
      expect(filter.to_params).to eq(when: "all")
      expect(filter(q: " expo ", type: "4", liaison: "unassigned", status: "assigned", dir: "desc").to_params)
        .to eq(q: "expo", type: "4", liaison: "unassigned", status: "assigned", when: "all", dir: "desc")
    end

    it "limits shared_params to what the map honors" do
      expect(filter(q: "expo", status: "assigned", when: "past").shared_params).to eq(q: "expo")
    end
  end

  it "reads ActionController::Parameters" do
    params = ActionController::Parameters.new(q: "expo", liaison: [ "1" ], controller: "events")

    result = filter(params)
    expect(result.q).to eq("expo")
    expect(result.liaison).to eq("all")
  end
end
