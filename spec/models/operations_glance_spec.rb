require "rails_helper"

RSpec.describe OperationsGlance do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  # Wednesday, March 10 2027, 09:00 wall-clock.
  let(:now) { Time.zone.local(2027, 3, 10, 9, 0) }

  subject(:glance) { described_class.new(account: account, now: now) }

  def event_at(day, hour, title: "Event", account: self.account, host: nil, **attributes)
    starts_at = Time.zone.local(2027, 3, day, hour)
    create(:event, account: account, title: title, starts_at: starts_at, ends_at: starts_at + 2.hours, **attributes)
      .tap { |event| event.assign_to!(host, by: admin) if host }
  end

  describe "#awaiting_assignment_count" do
    it "counts every unassigned event in the account, like the Requests screen" do
      event_at(1, 10) # past, still awaiting
      event_at(20, 10)
      event_at(21, 10, host: create(:liaison, account: account))
      event_at(20, 10, account: create(:account))

      expect(glance.awaiting_assignment_count).to eq(2)
    end
  end

  describe "#urgent_requests" do
    it "is the soonest upcoming unassigned events, capped" do
      event_at(1, 10, title: "Past")
      later = event_at(25, 10, title: "Later")
      soonest = event_at(10, 14, title: "Soonest")
      middle = Array.new(3) { |i| event_at(15 + i, 10, title: "Middle #{i}") }

      expect(glance.urgent_requests).to eq([ soonest, *middle ])
      expect(glance.urgent_requests).not_to include(later)
    end
  end

  describe "#happening_today / #happening_tomorrow" do
    it "lists the account's non-cancelled events on each wall-clock day, in order" do
      late = event_at(10, 18, host: create(:liaison, account: account))
      early = event_at(10, 7)
      event_at(10, 12).update!(status: :cancelled)
      tomorrow = event_at(11, 23)
      event_at(10, 10, account: create(:account))

      expect(glance.happening_today).to eq([ early, late ])
      expect(glance.happening_tomorrow).to eq([ tomorrow ])
      expect(glance.finished?(early)).to be(false)
    end
  end

  describe "#short_staffed" do
    let(:liaison) { create(:liaison, account: account) }

    it "finds hosted events over the co-staffing threshold with only one host, soon" do
      solo = event_at(12, 10, host: liaison, estimated_attendees: 600)
      event_at(12, 10, host: liaison, estimated_attendees: 200)
      event_at(28, 10, host: liaison, estimated_attendees: 600) # past the lookahead
      event_at(13, 10, host: liaison, estimated_attendees: 600)
        .tap { |event| event.assign_to!(create(:liaison, account: account), by: admin) }

      expect(glance.short_staffed).to eq([ solo ])
      expect(glance.needs_attention?).to be(true)
    end

    it "uses the account's own threshold when it has one" do
      create(:assignment_rule, account: account, key: "co_staffing_attendee_threshold", threshold: 100)
      event = event_at(12, 10, host: liaison, estimated_attendees: 150)

      expect(glance.short_staffed).to eq([ event ])
    end

    it "agrees with Event#requires_second_liaison? && !co_staffed? on the default threshold" do
      events = [ 499, 500, 501 ].map { |attendees| event_at(12, 10, host: liaison, estimated_attendees: attendees) }
      expected = events.select { |event| event.requires_second_liaison? && !event.co_staffed? }

      expect(glance.short_staffed).to eq(expected)
    end
  end

  it "lists requests and short-staffed events together, soonest first" do
    request = event_at(20, 10)
    short = event_at(12, 10, host: create(:liaison, account: account), estimated_attendees: 600)

    expect(glance.needing_hosts).to eq([ short, request ])
  end

  it "needs no attention when everything upcoming is staffed" do
    event_at(12, 10, host: create(:liaison, account: account))

    expect(glance.needs_attention?).to be(false)
  end
end
