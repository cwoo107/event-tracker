require "rails_helper"

RSpec.describe EventLog do
  let(:today) { Date.new(2026, 6, 30) }
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:alice) { create(:liaison, account: account) }
  let(:bob) { create(:liaison, account: account) }
  let(:outreach) { create(:event_type, account: account, name: "Outreach") }
  let(:training) { create(:event_type, account: account, name: "Training") }

  # A Wednesday in June 2026 unless told otherwise.
  def log_event(day: 10, hour: 9, host: nil, status: nil, type: outreach, **attributes)
    starts_at = Time.zone.local(2026, 6, day, hour)
    event = create(:event, account: account, event_type: type, starts_at: starts_at, ends_at: starts_at + 2.hours, **attributes)
    Array(host).each { |assignee| event.assign_to!(assignee, by: admin) }
    event.update!(status: status) if status
    event
  end

  def log(params = {})
    described_class.new(account: account, params: params, reference_date: today)
  end

  describe "#events" do
    it "lists every event in the period, earliest first, in this account only" do
      later = log_event(day: 20, host: alice)
      earlier = log_event(day: 5)
      cancelled = log_event(day: 12, status: :cancelled)
      log_event(day: 1, hour: 9).update!(starts_at: Time.zone.local(2025, 12, 31, 9), ends_at: Time.zone.local(2025, 12, 31, 11))
      create(:event, account: create(:account), starts_at: Time.zone.local(2026, 6, 10, 9), ends_at: Time.zone.local(2026, 6, 10, 11))

      expect(log.events).to eq([ earlier, cancelled, later ])
    end

    it "includes events on the period's last day" do
      last_day = log_event(day: 30, hour: 23)

      expect(log(range: "month", month: "2026-06").events).to eq([ last_day ])
    end

    it "preloads what each row reads" do
      log_event(host: [ alice, bob ])
      event = log.events.first

      expect(event.association(:event_type)).to be_loaded
      expect(event.association(:active_assignments)).to be_loaded
      expect(event.active_assignments.first.association(:user)).to be_loaded
    end
  end

  describe "filters" do
    let!(:alice_outreach) { log_event(day: 3, host: alice) }
    let!(:bob_training) { log_event(day: 4, host: bob, type: training, status: :completed) }
    let!(:unassigned) { log_event(day: 5) }

    it "narrows by host, type, and status" do
      expect(log(liaison: alice.id.to_s).events).to eq([ alice_outreach ])
      expect(log(liaison: "unassigned").events).to eq([ unassigned ])
      expect(log(type: training.id.to_s).events).to eq([ bob_training ])
      expect(log(status: "completed").events).to eq([ bob_training ])
    end

    it "narrows to a non-liaison host" do
      coordinator = create(:user, :coordinator, account: account)
      hosted = log_event(day: 6, host: coordinator)

      expect(log(liaison: "user-#{coordinator.id}").events).to eq([ hosted ])
    end

    it "describes the filters in words" do
      expect(log.filter_labels).to eq(host: "All hosts", type: "All event types", status: "All statuses")
      expect(log(liaison: alice.id.to_s, type: training.id.to_s, status: "completed").filter_labels)
        .to eq(host: alice.name, type: "Training", status: "Complete")
      expect(log(liaison: "unassigned").filter_labels[:host]).to eq("Unassigned")
    end

    it "carries the period and filters in to_params" do
      expect(log(range: "month", month: "2026-05", liaison: alice.id.to_s, q: "ignored").to_params)
        .to eq(range: "month", month: "2026-05", liaison: alice.id.to_s)
    end
  end

  describe "#totals" do
    it "counts every event but only totals hosted ones" do
      log_event(day: 1, host: alice, estimated_attendees: 100, overnight_approved: true, travel_date: Date.new(2026, 5, 31),
                drive_distance_meters: 160_934, drive_time_seconds: 7200, return_drive_distance_meters: 160_934, return_drive_time_seconds: 7200)
      log_event(day: 6, host: bob, status: :completed, estimated_attendees: 40) # a Saturday
      log_event(day: 8, estimated_attendees: 999, drive_distance_meters: 999_999)
      log_event(day: 9, host: alice, status: :cancelled, estimated_attendees: 999, drive_time_seconds: 99_999)

      totals = log.totals

      expect(totals).to have_attributes(events: 4, hosted: 2, completed: 1, unassigned: 1, cancelled: 1,
                                        attendance: 140, miles: 200, drive_minutes: 240, drive_hours: 4,
                                        weekend: 1, overnight: 1)
    end

    it "counts a chained trip's miles once" do
      first = log_event(hour: 8, host: alice, drive_distance_meters: 80_000, drive_time_seconds: 3600)
      log_event(hour: 12, host: alice, previous_event: first, drive_distance_meters: 40_000, drive_time_seconds: 1800,
                return_drive_distance_meters: 90_000, return_drive_time_seconds: 5400)

      totals = log.totals

      expect(totals.miles).to eq((210_000 / 1609.344).round)
      expect(totals.drive_minutes).to eq(180)
    end

    it "is all zeros for an empty period" do
      expect(log.totals).to have_attributes(events: 0, hosted: 0, attendance: 0, miles: 0, drive_minutes: 0, weekend: 0, overnight: 0)
      expect(log.events).to be_empty
    end
  end

  describe "breakdowns" do
    it "counts hosted events by type and by region, most common first" do
      log_event(day: 1, host: alice, type: training, county: "Yolo")
      log_event(day: 2, host: alice, type: training, county: "Sacramento")
      log_event(day: 3, host: alice, county: nil, city: "Reno", state: "NV")
      log_event(day: 4, host: alice, county: nil, city: "Nowhere")
      log_event(day: 5, county: "Yolo") # unassigned - not counted

      expect(log.counts_by_type).to eq([ [ "Training", 2 ], [ "Outreach", 2 ] ].sort_by { |name, count| [ -count, name ] })
      expect(log.counts_by_region).to eq([ [ "Sacramento Valley", 2 ], [ "Nevada", 1 ], [ "Unmapped", 1 ] ])
    end
  end

  describe "#host_rows" do
    it "totals each host's hosted events, listing idle liaisons at zero" do
      coordinator = create(:user, :coordinator, account: account)
      log_event(day: 6, host: alice, drive_distance_meters: 16_093, drive_time_seconds: 3600) # Saturday
      log_event(day: 8, host: [ alice, coordinator ])
      log_event(day: 9, host: bob, status: :cancelled)
      create(:liaison, account: account, active: false)

      rows = log.host_rows

      expect(rows.map(&:name)).to eq([ alice.name, coordinator.name, bob.name ])
      expect(rows.first).to have_attributes(events: 2, weekend: 1, miles: 10, drive_minutes: 60, liaison: alice, color: alice.color)
      expect(rows.second).to have_attributes(events: 1, liaison: nil, color: Assignment::NEUTRAL_HOST_COLOR)
      expect(rows.third.events).to eq(0)
    end

    it "shows only the host the log is narrowed to" do
      log_event(host: [ alice, bob ])

      expect(log(liaison: bob.id.to_s).host_rows.map(&:name)).to eq([ bob.name ])
      expect(log(liaison: "unassigned").host_rows).to be_empty
    end

    it "never names a host from another account" do
      outsider = create(:user, :coordinator, account: create(:account), name: "Outside Person")

      log = log(liaison: "user-#{outsider.id}")

      expect(log.host_rows).to be_empty
      expect(log.filter_labels[:host]).not_to eq("Outside Person")
    end
  end

  it "names the PDF after the period" do
    expect(log(range: "custom", from: "2026-01-01", to: "2026-06-30").filename)
      .to eq("usan-event-log-2026-01-01-to-2026-06-30.pdf")
  end
end
