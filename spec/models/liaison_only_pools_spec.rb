require "rails_helper"

# A non-liaison member (coordinator/admin) can host an event directly, but
# must never enter any liaison pool: ranking/auto-assign, calendar
# capacity, dashboard rows, or burnout risk.
RSpec.describe "Liaison-only pools", type: :model do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:coordinator) { create(:user, :coordinator, account: account) }
  let!(:liaison) { create(:liaison, account: account) }
  let(:event) { create(:event, account: account) }

  before do
    create(:assignment_setting, account: account)
    create(:event, account: account).assign_to!(coordinator, by: admin)
  end

  it "Scoring::Ranking ranks only liaisons" do
    ranking = Scoring::Ranking.new(event)

    expect(ranking.candidates.map(&:liaison)).to eq([ liaison ])
    expect(ranking.best.liaison).to eq(liaison)
  end

  it "Scoring::Ranking has no candidate at all when the account has only non-liaison members" do
    liaison.update!(active: false)

    expect(Scoring::Ranking.new(event).best).to be_nil
  end

  it "DashboardReport and RiskAssessment cover liaisons only" do
    report = DashboardReport.new(account: account)

    expect(report.liaison_rows.map(&:liaison)).to eq([ liaison ])
    expect(RiskAssessment.new(account: account).results.map(&:liaison)).to eq([ liaison ])
  end

  it "CalendarMonth sizes capacity from liaisons only" do
    calendar = CalendarMonth.new(account: account, year: event.starts_at.year, month: event.starts_at.month)
    target = AssignmentSetting.for(account).weekly_target

    # one liaison in the pool - the coordinator host doesn't add capacity
    expect(calendar.total_slots).to eq(1 * target * calendar.weeks.size)
  end
end
