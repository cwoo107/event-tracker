require "rails_helper"

RSpec.describe DashboardReport do
  let(:account) { create(:account) }

  before { create(:assignment_setting, account: account) }

  describe "#upcoming_events" do
    it "leaves out cancelled events, which aren't waiting on anyone" do
      upcoming = create(:event, account: account, starts_at: 3.days.from_now, ends_at: 3.days.from_now + 2.hours)
      create(:event, account: account, status: :cancelled, starts_at: 4.days.from_now, ends_at: 4.days.from_now + 2.hours)

      expect(described_class.new(account: account).upcoming_events).to eq([ upcoming ])
    end
  end

  describe "#open_requests_count" do
    it "counts the triage queue the Requests tab shows" do
      create(:event, account: account)
      create(:event, account: account, status: :cancelled)

      expect(described_class.new(account: account).open_requests_count)
        .to eq(account.events_awaiting_assignment.count).and eq(1)
    end
  end
end
