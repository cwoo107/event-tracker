require "rails_helper"

RSpec.describe RiskAssessment do
  let(:account) { create(:account) }

  before { create(:assignment_setting, account: account) }

  describe "#for" do
    # A single profile only needs its own assessment (plus the team
    # averages), not every teammate's - the roster that shows everyone's
    # isn't on screen in the app.
    it "assesses only the liaison asked about" do
      liaison = create(:liaison, account: account)
      teammate = create(:liaison, account: account)
      allow(teammate).to receive(:events_in_week).and_call_original

      result = described_class.new(account: account, pool: [ liaison, teammate ]).for(liaison)

      expect(result.liaison).to eq(liaison)
      expect(teammate).not_to have_received(:events_in_week)
    end

    it "agrees with the full results, and is nil for someone outside the pool" do
      liaison = create(:liaison, account: account)
      outsider = create(:liaison, account: account, active: false)
      assessment = described_class.new(account: account, pool: [ liaison ])

      expect(assessment.for(liaison)).to eq(assessment.results.sole)
      expect(assessment.for(outsider)).to be_nil
    end
  end
end
