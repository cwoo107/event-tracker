require "rails_helper"

RSpec.describe LiaisonRemoval do
  let(:account) { create(:account) }
  let!(:admin) { create(:user, :admin, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:user) { liaison.user }

  context "when this is the person's only organization" do
    it "destroys the login outright when nothing here points at it" do
      described_class.new(liaison).perform!

      expect(Liaison.exists?(liaison.id)).to be(false)
      expect(User.exists?(user.id)).to be(false)
    end

    it "anonymises the login when a note they wrote stays behind" do
      Note.create!(event: create(:event, account: account), author: user, body: "Gate code 4411.")

      described_class.new(liaison).perform!

      expect(Liaison.exists?(liaison.id)).to be(false)
      expect(user.reload).to be_former_member
      expect(user.account_memberships).to be_empty
    end

    it "keeps a material item they ticked off ticked, without the attribution" do
      item = create(:event_material_item, event: create(:event, account: account), checked: true, checked_by: user)

      described_class.new(liaison).perform!

      expect(item.reload).to be_checked
      expect(item.checked_by).to be_nil
    end
  end

  context "when the person belongs to another organization too" do
    let(:other_account) { create(:account) }

    before { create(:account_membership, user: user, account: other_account, role: :liaison) }

    it "removes only the profile and membership here, keeping the login and its attributions" do
      item = create(:event_material_item, event: create(:event, account: account), checked: true, checked_by: user)

      described_class.new(liaison).perform!

      expect(Liaison.exists?(liaison.id)).to be(false)
      expect(user.reload).not_to be_former_member
      expect(user.accounts).to eq([ other_account ])
      expect(item.reload.checked_by).to eq(user)
    end

    it "signs them out of this organization only" do
      here = user.sessions.create!(account: account)
      there = user.sessions.create!(account: other_account)

      described_class.new(liaison).perform!

      expect(Session.exists?(here.id)).to be(false)
      expect(Session.exists?(there.id)).to be(true)
    end
  end
end
