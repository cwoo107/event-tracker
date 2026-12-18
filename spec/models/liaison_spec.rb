require "rails_helper"

RSpec.describe Liaison, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  describe "validations" do
    it { is_expected.to validate_presence_of(:color) }
    describe "color uniqueness" do
      subject { create(:liaison, color: "#1f8a4c") }

      it { is_expected.to validate_uniqueness_of(:color).scoped_to(:account_id) }
    end

    it "does not let an existing admin also become a liaison" do
      account = create(:account)
      admin = create(:user)
      create(:account_membership, user: admin, account: account, role: :admin)

      liaison = build(:liaison, user: admin, account: account)

      expect(liaison).not_to be_valid
      expect(liaison.errors[:user]).to include("must have the liaison role")
    end

    it "bumps a brand-new membership up to the liaison role" do
      account = create(:account)
      user = create(:user)

      liaison = create(:liaison, user: user, account: account)

      expect(liaison).to be_valid
      expect(AccountMembership.find_by(user: user, account: account)).to be_liaison
    end

    it "rejects malformed colors" do
      liaison = build(:liaison, color: "green")
      expect(liaison).not_to be_valid
    end

    it "requires a region from the fixed list" do
      liaison = build(:liaison, region: "Tahoe")
      expect(liaison).not_to be_valid
    end

    # A deleted member's profile is kept, deactivated, for the event log.
    # Turning it back on would put someone who can't sign in back in the
    # auto-assign pool.
    it "won't reactivate the profile of someone who has left the organization" do
      account = create(:account)
      create(:user, :admin, account: account)
      liaison = create(:liaison, account: account)
      create(:assignment, event: create(:event, account: account, status: :completed), liaison: liaison)
      UserDeletion.new(liaison.user).perform!

      expect(liaison.reload.update(active: true)).to be(false)
      expect(liaison.errors[:active]).to include("can't be turned back on - #{liaison.name} is no longer a member of this organization")
      expect(liaison.reload).not_to be_active
      expect(AccountMembership.where(user: liaison.user, account: account)).to be_empty
    end

    it "still reactivates a current member's profile" do
      liaison = create(:liaison, active: false)

      expect(liaison.update(active: true)).to be(true)
    end
  end

  describe "#available_weeks" do
    it "returns the org's full work-week calendar when there is no time off" do
      create(:assignment_setting, work_weeks_per_year: 46, weekly_target: 2)
      liaison = create(:liaison)

      expect(liaison.available_weeks(2026)).to eq(46)
    end

    it "subtracts full weeks of time off from the calendar" do
      create(:assignment_setting, work_weeks_per_year: 46, weekly_target: 2)
      liaison = create(:liaison)
      create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2026, 7, 1), ends_on: Date.new(2026, 7, 14))

      expect(liaison.available_weeks(2026)).to eq(44)
    end
  end

  describe "#upcoming_time_offs" do
    it "is time off that hasn't ended by the reference date, soonest first" do
      liaison = create(:liaison)
      later = create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2027, 5, 1), ends_on: Date.new(2027, 5, 7))
      current = create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2027, 3, 8), ends_on: Date.new(2027, 3, 10))
      create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2027, 3, 1), ends_on: Date.new(2027, 3, 9))
      create(:liaison_time_off, starts_on: Date.new(2027, 3, 10), ends_on: Date.new(2027, 3, 12))

      expect(liaison.upcoming_time_offs(reference_date: Date.new(2027, 3, 10))).to eq([ current, later ])
    end

    # 01:00 UTC on Dec 19 is still the evening of Dec 18 in California.
    it "keeps time off ending today until the local day is over" do
      liaison = create(:liaison)
      ending_today = create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2026, 12, 15), ends_on: Date.new(2026, 12, 18))

      travel_to Time.utc(2026, 12, 19, 1, 0) do
        expect(liaison.upcoming_time_offs).to eq([ ending_today ])
      end
    end
  end

  describe "#annual_target" do
    it "is the org-wide weekly target multiplied by available weeks" do
      create(:assignment_setting, work_weeks_per_year: 46, weekly_target: 2)
      liaison = create(:liaison)

      expect(liaison.annual_target(2026)).to eq(92)
    end

    it "drops as vacation time increases, uniformly for every liaison" do
      create(:assignment_setting, work_weeks_per_year: 46, weekly_target: 2)
      liaison = create(:liaison)
      create(:liaison_time_off, liaison: liaison, starts_on: Date.new(2026, 8, 1), ends_on: Date.new(2026, 8, 21))

      expect(liaison.annual_target(2026)).to eq(86)
    end
  end
end
