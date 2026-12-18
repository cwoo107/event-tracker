require "rails_helper"

RSpec.describe TodayBriefing do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account, name: "Avery Quinn") }
  let(:liaison) { create(:liaison, account: account) }
  let(:now) { Time.zone.local(2027, 3, 10, 9, 0) }

  def briefing(user:, oversees:, liaison: nil, at: now)
    described_class.new(user: user, account: account, oversees: oversees, liaison: liaison, now: at)
  end

  def hosted_event(starts_at, host:)
    create(:event, account: account, starts_at: starts_at, ends_at: starts_at + 2.hours)
      .tap { |event| event.assign_to!(host, by: admin) }
  end

  describe ".local_now" do
    it "reads the current instant as wall-clock time where the events happen" do
      # 01:30 UTC on the 11th is still 17:30 on the 10th in Pacific time.
      local = described_class.local_now(Time.utc(2027, 3, 11, 1, 30))

      expect(local.to_date).to eq(Date.new(2027, 3, 10))
      expect(local.hour).to eq(17)
    end
  end

  it "greets by time of day and first name" do
    expect(briefing(user: admin, oversees: true).greeting).to eq("Good morning")
    expect(briefing(user: admin, oversees: true, at: now.change(hour: 13)).greeting).to eq("Good afternoon")
    expect(briefing(user: admin, oversees: true, at: now.change(hour: 21)).greeting).to eq("Good evening")
    expect(briefing(user: admin, oversees: true).first_name).to eq("Avery")
  end

  it "always shows a liaison their schedule, and gives them no operations glance" do
    today = briefing(user: liaison.user, oversees: false, liaison: liaison)

    expect(today.show_schedule?).to be(true)
    expect(today.operations).to be_nil
    expect(today.schedule_first?).to be(true)
  end

  it "shows a coordinator who hosts nothing only the operations glance" do
    today = briefing(user: admin, oversees: true)

    expect(today.show_schedule?).to be(false)
    expect(today.operations).to be_a(OperationsGlance)
  end

  it "leads a hosting coordinator with their own day only when they're out today or tomorrow" do
    coordinator = create(:user, :coordinator, account: account)
    hosted_event(now + 5.days, host: coordinator)
    expect(briefing(user: coordinator, oversees: true).show_schedule?).to be(true)
    expect(briefing(user: coordinator, oversees: true).schedule_first?).to be(false)

    hosted_event(now + 1.day, host: coordinator)
    expect(briefing(user: coordinator, oversees: true).schedule_first?).to be(true)
  end

  it "finds time off covering today" do
    time_off = create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2027, 3, 8), ends_on: Date.new(2027, 3, 12))
    create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2027, 4, 1), ends_on: Date.new(2027, 4, 2))

    expect(briefing(user: liaison.user, oversees: false, liaison: liaison).time_off).to eq(time_off)
    expect(briefing(user: admin, oversees: true).time_off).to be_nil
  end
end
