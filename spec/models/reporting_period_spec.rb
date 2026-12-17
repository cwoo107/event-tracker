require "rails_helper"

RSpec.describe ReportingPeriod do
  let(:today) { Date.new(2026, 12, 11) }

  def period(params = {})
    described_class.new(params, reference_date: today)
  end

  it "defaults to the fiscal year so far" do
    expect(period).to have_attributes(preset: "fy", starts_on: Date.new(2026, 1, 1), ends_on: today, label: "FY 2026")
    expect(period.date_range_label).to eq("Jan 1 – Dec 11, 2026")
  end

  it "falls back to the fiscal year for an unknown range" do
    expect(period(range: "forever").preset).to eq("fy")
  end

  it "covers the current quarter so far" do
    expect(period(range: "quarter")).to have_attributes(starts_on: Date.new(2026, 10, 1), ends_on: today, label: "Q4 2026")
  end

  it "covers the last 30 days, today included" do
    expect(period(range: "last30")).to have_attributes(starts_on: Date.new(2026, 11, 12), ends_on: today)
  end

  describe "month" do
    it "covers a whole past month" do
      expect(period(range: "month", month: "2026-02"))
        .to have_attributes(starts_on: Date.new(2026, 2, 1), ends_on: Date.new(2026, 2, 28), label: "February 2026")
    end

    it "runs the current month through today" do
      expect(period(range: "month", month: "2026-12")).to have_attributes(starts_on: Date.new(2026, 12, 1), ends_on: today)
    end

    it "uses the current month for a future or unparseable month" do
      expect(period(range: "month", month: "2027-03").starts_on).to eq(Date.new(2026, 12, 1))
      expect(period(range: "month", month: "nope").starts_on).to eq(Date.new(2026, 12, 1))
    end

    it "offers the last 24 months, newest first" do
      options = period.month_options

      expect(options.size).to eq(24)
      expect(options.first).to eq([ "December 2026", "2026-12" ])
      expect(options.last).to eq([ "January 2025", "2025-01" ])
    end
  end

  describe "custom" do
    it "takes the dates literally, including the future" do
      custom = period(range: "custom", from: "2026-11-01", to: "2027-01-31")

      expect(custom).to have_attributes(starts_on: Date.new(2026, 11, 1), ends_on: Date.new(2027, 1, 31), label: "Custom range")
      expect(custom.date_range_label).to eq("Nov 1, 2026 – Jan 31, 2027")
    end

    it "flips a reversed range" do
      expect(period(range: "custom", from: "2026-06-30", to: "2026-06-01"))
        .to have_attributes(starts_on: Date.new(2026, 6, 1), ends_on: Date.new(2026, 6, 30))
    end

    it "defaults missing or invalid ends instead of raising" do
      expect(period(range: "custom", from: "2026-02-31", to: [ "x" ]))
        .to have_attributes(starts_on: Date.new(2026, 1, 1), ends_on: today)
    end
  end

  it "covers whole days in the time range" do
    range = period(range: "custom", from: "2026-03-01", to: "2026-03-02").time_range

    expect(range.begin).to eq(Time.zone.local(2026, 3, 1))
    expect(range.end).to eq(Time.zone.local(2026, 3, 2).end_of_day)
  end

  it "round-trips through to_params" do
    %w[fy quarter last30].each { |preset| expect(period(range: preset).to_params).to eq(range: preset) }
    expect(period(range: "month", month: "2026-05").to_params).to eq(range: "month", month: "2026-05")
    expect(period(range: "custom", from: "2026-05-01", to: "2026-05-09").to_params)
      .to eq(range: "custom", from: "2026-05-01", to: "2026-05-09")
  end
end
