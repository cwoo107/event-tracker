require "rails_helper"

# Event's manual-hosting API (add_host!, promote_to_primary!, display
# helpers). Core assign_to!/unassign! role behavior lives in event_spec.rb.
RSpec.describe Event, type: :model do
  let(:event) { create(:event) }
  let(:account) { event.account }
  let(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:coordinator) { create(:user, :coordinator, account: account) }

  describe "#add_host!" do
    it "adds a non-liaison member in the requested role" do
      event.add_host!(liaison, by: admin)
      assignment = event.add_host!(coordinator, by: admin, role: :secondary)

      expect(assignment).to be_role_secondary
      expect(assignment.user).to eq(coordinator)
      expect(assignment.liaison).to be_nil
    end

    it "makes a requested secondary the primary when nobody leads yet" do
      assignment = event.add_host!(coordinator, by: admin, role: :secondary)

      expect(assignment).to be_role_primary
    end

    it "returns nil and adds nothing when they're already hosting" do
      event.add_host!(liaison, by: admin)

      expect { expect(event.add_host!(liaison.user, by: admin)).to be_nil }.not_to change(Assignment, :count)
    end
  end

  describe "#hosted_by?" do
    it "recognizes a liaison by either its Liaison or its User" do
      event.add_host!(liaison, by: admin)

      expect(event.hosted_by?(liaison)).to be(true)
      expect(event.hosted_by?(liaison.user)).to be(true)
      expect(event.hosted_by?(coordinator)).to be(false)
    end
  end

  describe "#promote_to_primary!" do
    it "swaps roles with the current primary and logs it" do
      first = event.add_host!(liaison, by: admin)
      second = event.add_host!(coordinator, by: admin)

      expect { event.promote_to_primary!(second, by: admin) }.to change(event.activities, :count).by(1)

      expect(second.reload).to be_role_primary
      expect(first.reload).to be_role_secondary
      expect(event.reload.primary_host).to eq(coordinator)
      expect(event.activities.last.action).to eq("changed primary host")
    end

    it "is a no-op for the current primary" do
      first = event.add_host!(liaison, by: admin)

      expect { event.promote_to_primary!(first, by: admin) }.not_to change(event.activities, :count)
      expect(first.reload).to be_role_primary
    end
  end

  describe "#host_assignments and #lead_assignment" do
    it "orders primary first, then secondaries in the order added" do
      a = event.add_host!(liaison, by: admin)
      b = event.add_host!(coordinator, by: admin)
      c = event.add_host!(create(:user, :admin, account: account), by: admin, role: :primary)

      event.reload
      expect(event.host_assignments).to eq([ c, a, b ])
      expect(event.lead_assignment).to eq(c)
    end

    it "is nil when nobody's hosting" do
      expect(event.lead_assignment).to be_nil
    end
  end
end
