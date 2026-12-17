require "rails_helper"

RSpec.describe Assignment, type: :model do
  it { is_expected.to belong_to(:event) }
  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:liaison).optional }
  it { is_expected.to define_enum_for(:role).with_values(primary: 0, secondary: 1).with_prefix }
  it { is_expected.to belong_to(:assigned_by).class_name("User").optional }

  it "defaults to the manual assignment method" do
    assignment = create(:assignment)
    expect(assignment).to be_assignment_method_manual
  end

  it "defaults to accepted and active" do
    assignment = create(:assignment)
    expect(assignment).to be_assignment_status_accepted
    expect(assignment).to be_active
  end

  describe ".active" do
    it "scopes to assignments not yet superseded" do
      current = create(:assignment, active: true)
      superseded = create(:assignment, active: false)

      expect(Assignment.active).to contain_exactly(current)
      expect(Assignment.active).not_to include(superseded)
    end
  end

  describe ".recent_first" do
    it "orders by created_at descending" do
      older = create(:assignment, created_at: 2.days.ago)
      newer = create(:assignment, created_at: 1.hour.ago)

      expect(Assignment.recent_first).to eq([ newer, older ])
    end
  end

  describe "host" do
    it "sets the host user from the liaison automatically" do
      liaison = create(:liaison)
      assignment = Assignment.new(liaison: liaison)

      expect(assignment.user).to eq(liaison.user)
    end

    it "sets the host user when only liaison_id is given" do
      liaison = create(:liaison)
      assignment = build(:assignment, liaison: nil)
      assignment.liaison_id = liaison.id
      assignment.user = nil

      assignment.valid?

      expect(assignment.user).to eq(liaison.user)
    end

    it "rejects a host user who isn't the liaison's user" do
      assignment = build(:assignment)
      assignment.user = create(:user)

      expect(assignment).not_to be_valid
      expect(assignment.errors[:user]).to include("must be the liaison's user")
    end

    it "can be hosted by a plain account member with no liaison" do
      assignment = create(:assignment, :non_liaison_host)

      expect(assignment.liaison).to be_nil
      expect(assignment.user).to be_present
    end
  end

  describe "#host_name, #host_initials, #host_color" do
    it "uses the liaison's user and color for a liaison-backed assignment" do
      liaison = create(:liaison, color: "#1F8A4C")
      liaison.user.update!(name: "Caleb Bennett")
      assignment = build(:assignment, liaison: liaison)

      expect(assignment.host_name).to eq("Caleb Bennett")
      expect(assignment.host_initials).to eq("CB")
      expect(assignment.host_color).to eq("#1F8A4C")
    end

    it "falls back to a neutral color for a non-liaison host" do
      assignment = build(:assignment, :non_liaison_host)

      expect(assignment.host_color).to eq(Assignment::NEUTRAL_HOST_COLOR)
    end
  end

  describe "role default from the factory" do
    it "makes the first active assignment primary and the next secondary" do
      event = create(:event)
      first = create(:assignment, event: event)
      second = create(:assignment, event: event)

      expect(first).to be_role_primary
      expect(second).to be_role_secondary
    end
  end
end
