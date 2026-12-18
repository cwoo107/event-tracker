require "rails_helper"

RSpec.describe CalendarMonth, type: :model do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }

  # March 2027 starts on a Monday: the grid runs Sun Feb 28 - Sat Apr 3.
  let(:calendar) { described_class.new(account: account, year: 2027, month: 3) }

  def at(date, hour)
    Date.parse(date).in_time_zone.change(hour: hour)
  end

  def make_event(date, hour: 10, **attrs)
    create(:event, account: account, starts_at: at(date, hour), ends_at: at(date, hour + 2), **attrs)
  end

  def entries_on(date, month: calendar)
    month.cell_for(Date.parse(date)).entries
  end

  before { create(:assignment_setting, account: account) }

  describe "#agenda_cell" do
    it "is the requested day when it falls in the month" do
      cell = calendar.agenda_cell(Date.new(2027, 3, 21), today: Date.new(2027, 3, 10))

      expect(cell.date).to eq(Date.new(2027, 3, 21))
    end

    it "falls back to today in the current month, ignoring a day from another month" do
      cell = calendar.agenda_cell(Date.new(2027, 4, 2), today: Date.new(2027, 3, 10))

      expect(cell.date).to eq(Date.new(2027, 3, 10))
    end

    it "is the 1st of any other month" do
      expect(calendar.agenda_cell(nil, today: Date.new(2027, 5, 4)).date).to eq(Date.new(2027, 3, 1))
    end

    it "carries that day's entries" do
      event = make_event("2027-03-21")

      expect(calendar.agenda_cell(Date.new(2027, 3, 21), today: Date.new(2027, 3, 10)).events).to eq([ event ])
    end
  end

  it "pads the grid to whole Sunday-first weeks" do
    expect(calendar.weeks.first.first.date).to eq(Date.new(2027, 2, 28))
    expect(calendar.weeks.last.last.date).to eq(Date.new(2027, 4, 3))
    expect(calendar.weeks).to all(have_attributes(size: 7))
  end

  it "puts events on their start date, ordered by time, and keeps DayCell#events" do
    late = make_event("2027-03-10", hour: 14)
    early = make_event("2027-03-10", hour: 9)

    cell = calendar.cell_for(Date.new(2027, 3, 10))
    expect(cell.entries).to all(be_a(CalendarMonth::EventEntry))
    expect(cell.events).to eq([ early, late ])
  end

  it "adds a travel day on travel_date, before the day's timed entries" do
    event = make_event("2027-03-11", overnight_approved: true, travel_date: Date.new(2027, 3, 10))
    event.assign_to!(liaison, by: admin)
    same_day = make_event("2027-03-10", hour: 8)

    entries = entries_on("2027-03-10")
    expect(entries.map(&:class)).to eq([ CalendarMonth::TravelDayEntry, CalendarMonth::EventEntry ])
    expect(entries.first.event).to eq(event)
    expect(entries.first.title).to eq("#{liaison.name} travel to #{event.title}")
    expect(entries.last.event).to eq(same_day)
    expect(entries_on("2027-03-11").map(&:class)).to eq([ CalendarMonth::EventEntry ])
  end

  it "shows a travel day whose event starts after the grid" do
    event = make_event("2027-04-05", overnight_approved: true, travel_date: Date.new(2027, 4, 3))

    expect(entries_on("2027-04-03").map(&:event)).to eq([ event ])
  end

  it "skips travel days for cancelled events and events without overnight" do
    make_event("2027-03-11", overnight_approved: true, travel_date: Date.new(2027, 3, 10), status: :cancelled)

    expect(entries_on("2027-03-10")).to be_empty
  end

  context "with a Google Calendar connection" do
    before { create(:google_calendar_connection, account: account) }

    it "shows Google items, multi-day all-day ones on every day they span" do
      offsite = create(:external_calendar_event, account: account, title: "Offsite", all_day: true,
                                                 starts_at: at("2027-03-03", 0), ends_at: Date.new(2027, 3, 5).in_time_zone.end_of_day)

      expect(calendar).to be_google_events
      %w[2027-03-03 2027-03-04 2027-03-05].each do |date|
        expect(entries_on(date).map(&:class)).to eq([ CalendarMonth::ExternalEntry ])
        expect(entries_on(date).first.external_event).to eq(offsite)
      end
      expect(entries_on("2027-03-06")).to be_empty
    end

    it "clips a span that started before the grid, and doesn't spill a timed item ending at midnight" do
      create(:external_calendar_event, account: account, all_day: true,
                                       starts_at: at("2027-02-20", 0), ends_at: Date.new(2027, 3, 1).in_time_zone.end_of_day)
      create(:external_calendar_event, account: account, title: "Late shift",
                                       starts_at: at("2027-03-08", 20), ends_at: at("2027-03-09", 0))

      expect(entries_on("2027-02-28").size).to eq(1)
      expect(entries_on("2027-03-01").size).to eq(1)
      expect(entries_on("2027-03-08").map(&:title)).to eq([ "Late shift" ])
      expect(entries_on("2027-03-09")).to be_empty
    end

    it "orders all-day items first, then everything timed by start" do
      event = make_event("2027-03-15", hour: 11)
      meeting = create(:external_calendar_event, account: account, starts_at: at("2027-03-15", 9), ends_at: at("2027-03-15", 10))
      holiday = create(:external_calendar_event, account: account, all_day: true,
                                                 starts_at: at("2027-03-15", 0), ends_at: Date.new(2027, 3, 15).in_time_zone.end_of_day)

      records = entries_on("2027-03-15").map { |entry| entry.try(:event) || entry.external_event }
      expect(records).to eq([ holiday, meeting, event ])
    end

    it "hides Google items while filtering by host" do
      create(:external_calendar_event, account: account, starts_at: at("2027-03-15", 9), ends_at: at("2027-03-15", 10))
      filtered = described_class.new(account: account, year: 2027, month: 3, liaison: liaison.id)

      expect(filtered).not_to be_google_events
      expect(entries_on("2027-03-15", month: filtered)).to be_empty
    end
  end

  it "shows no Google items without a connection" do
    create(:external_calendar_event, account: account, starts_at: at("2027-03-15", 9), ends_at: at("2027-03-15", 10))

    expect(calendar).not_to be_google_events
    expect(entries_on("2027-03-15")).to be_empty
  end

  it "filters events and travel days by host" do
    mine = make_event("2027-03-11", overnight_approved: true, travel_date: Date.new(2027, 3, 10))
    mine.assign_to!(liaison, by: admin)
    make_event("2027-03-11", hour: 14, overnight_approved: true, travel_date: Date.new(2027, 3, 10))
    filtered = described_class.new(account: account, year: 2027, month: 3, liaison: liaison.id.to_s)

    expect(filtered).to be_filtered
    expect(entries_on("2027-03-10", month: filtered).map(&:event)).to eq([ mine ])
    expect(entries_on("2027-03-11", month: filtered).map(&:event)).to eq([ mine ])

    unassigned = described_class.new(account: account, year: 2027, month: 3, liaison: "unassigned")
    expect(entries_on("2027-03-11", month: unassigned).map(&:event)).not_to include(mine)
  end

  it "ignores an unrecognized host filter" do
    expect(described_class.new(account: account, year: 2027, month: 3, liaison: "nope")).not_to be_filtered
  end

  it "never shows another account's events, travel days, or Google items" do
    other = create(:account)
    create(:google_calendar_connection, account: account)
    create(:event, account: other, starts_at: at("2027-03-11", 10), ends_at: at("2027-03-11", 12),
                   overnight_approved: true, travel_date: Date.new(2027, 3, 10))
    create(:external_calendar_event, account: other, starts_at: at("2027-03-10", 9), ends_at: at("2027-03-10", 10))

    expect(entries_on("2027-03-10")).to be_empty
    expect(entries_on("2027-03-11")).to be_empty
  end

  it "loads the whole grid in a fixed number of queries, however many hosted events there are" do
    create(:google_calendar_connection, account: account)
    count_queries = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        month = described_class.new(account: account, year: 2027, month: 3)
        month.weeks.flatten.flat_map(&:entries).each { |entry| entry.title && entry.try(:event)&.lead_assignment&.host_color }
      end
      queries
    end

    make_event("2027-03-11", overnight_approved: true, travel_date: Date.new(2027, 3, 10)).assign_to!(liaison, by: admin)
    baseline = count_queries.call

    3.times do |i|
      make_event("2027-03-1#{i + 2}", overnight_approved: true, travel_date: Date.new(2027, 3, 20 + i))
        .assign_to!(create(:liaison, account: account), by: admin)
    end
    create_list(:external_calendar_event, 3, account: account, starts_at: at("2027-03-15", 9), ends_at: at("2027-03-15", 10))

    expect(count_queries.call).to eq(baseline)
  end
end
