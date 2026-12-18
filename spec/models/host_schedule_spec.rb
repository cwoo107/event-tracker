require "rails_helper"

RSpec.describe HostSchedule do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  # Wednesday, March 10 2027, 09:00 wall-clock.
  let(:now) { Time.zone.local(2027, 3, 10, 9, 0) }

  subject(:schedule) { described_class.new(user: liaison.user, account: account, now: now) }

  def hosted_event(starts_at, title: "Event at #{starts_at.strftime('%b %-d %H:%M')}", host: liaison, **attributes)
    create(:event, account: account, title: title, starts_at: starts_at, ends_at: starts_at + 2.hours, **attributes)
      .tap { |event| event.assign_to!(host, by: admin) }
  end

  def at(day, hour, min = 0)
    Time.zone.local(2027, 3, day, hour, min)
  end

  it "is empty when nothing is hosted in the horizon" do
    hosted_event(at(10, 9) + 31.days)

    expect(schedule).to be_empty
    expect(schedule.next_up).to be_nil
  end

  it "only includes this person's active, non-cancelled events in this account" do
    mine = hosted_event(at(10, 13), title: "Mine")
    hosted_event(at(10, 14), title: "Someone else's", host: create(:liaison, account: account))
    hosted_event(at(11, 10), title: "Cancelled").update!(status: :cancelled)
    hosted_event(at(12, 10), title: "Handed off").tap { |event| event.unassign!(by: admin) }
    create(:event, title: "Other account", starts_at: at(10, 15), ends_at: at(10, 16))

    expect(schedule.events).to eq([ mine ])
  end

  it "covers coordinators hosting directly, without a Liaison profile" do
    coordinator = create(:user, :coordinator, account: account)
    event = hosted_event(at(11, 10), host: coordinator)

    expect(described_class.new(user: coordinator, account: account, now: now).events).to eq([ event ])
  end

  describe "#next_up" do
    it "is the first event not yet packed up, including one in progress" do
      done = hosted_event(at(10, 6, 0)) # 06:00-08:00, teardown to 08:30
      running = hosted_event(at(10, 9, 15)) # prep from 08:45
      later = hosted_event(at(10, 14))

      expect(schedule.next_up).to eq(running)
      expect(schedule.in_progress?(running)).to be(true)
      expect(schedule.finished?(done)).to be(true)
      expect(schedule.rest_of_today).to eq([ done, later ])
      expect(schedule.today_events).to eq([ done, running, later ])
    end

    it "skips an event already marked completed, leaving it among today's wrapped rows" do
      wrapped_early = hosted_event(at(10, 8, 30)).tap { |event| event.update!(status: :completed) }
      later = hosted_event(at(10, 14))

      expect(schedule.next_up).to eq(later)
      expect(schedule.rest_of_today).to eq([ wrapped_early ])
    end

    it "can be a later day when today is done" do
      hosted_event(at(10, 6))
      friday = hosted_event(at(12, 10))

      expect(schedule.next_up).to eq(friday)
      expect(schedule.this_week.flat_map(&:events)).to be_empty
    end
  end

  it "groups the rest of the week and what's after it by day, without repeating next up" do
    next_up = hosted_event(at(10, 13))
    thursday = hosted_event(at(11, 10))
    sunday_a = hosted_event(at(14, 9))
    sunday_b = hosted_event(at(14, 15))
    monday = hosted_event(at(15, 10))
    in_a_month = hosted_event(at(10, 10) + 30.days)

    expect(schedule.next_up).to eq(next_up)
    expect(schedule.this_week.map(&:date)).to eq([ Date.new(2027, 3, 11), Date.new(2027, 3, 14) ])
    expect(schedule.this_week.map(&:events)).to eq([ [ thursday ], [ sunday_a, sunday_b ] ])
    expect(schedule.coming_up.map(&:events)).to eq([ [ monday ], [ in_a_month ] ])
  end

  it "has no rest of the week on a Sunday" do
    sunday = described_class.new(user: liaison.user, account: account, now: at(14, 8))
    hosted_event(at(14, 10))
    monday = hosted_event(at(15, 10))

    expect(sunday.this_week).to be_empty
    expect(sunday.coming_up.flat_map(&:events)).to eq([ monday ])
  end

  it "loads every event and what its card reads in a fixed number of queries" do
    material = create(:material_item, account: account)
    count_queries = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        fresh = described_class.new(user: liaison.user, account: account, now: now)
        fresh.events.each do |event|
          ChecklistProgress.for(event)
          event.host_assignments.each { |assignment| [ assignment.host_name, assignment.host_color ] }
          [ event.event_type.name, event.drive_origin_event&.title, event.continuing_event ]
        end
      end
      queries
    end

    # A chained pair from the start, so the baseline already pays for
    # loading both directions of a drive chain.
    first = hosted_event(at(10, 13))
    hosted_event(at(10, 17), previous_event: first)
    create(:event_material_item, event: first, material_item: material, checked: true)
    baseline = count_queries.call

    3.times do |i|
      event = hosted_event(at(11 + i, 10))
      event.assign_to!(create(:user, :coordinator, account: account), by: admin)
      create(:event_material_item, event: event, material_item: material)
    end

    expect(count_queries.call).to eq(baseline)
  end
end
