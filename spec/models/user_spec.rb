require "rails_helper"

RSpec.describe User, type: :model do
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_presence_of(:email_address) }

  it "downcases and strips the email address" do
    user = create(:user, email_address: "  Caleb@USANMarketing.example ")
    expect(user.email_address).to eq("caleb@usanmarketing.example")
  end

  describe "#short_name" do
    it "abbreviates to first name plus last initial" do
      user = build(:user, name: "Caleb Bennett")
      expect(user.short_name).to eq("Caleb B.")
    end

    it "handles a single-word name gracefully" do
      user = build(:user, name: "Caleb")
      expect(user.short_name).to eq("Caleb")
    end

    it "leaves a deleted member's anonymised name whole" do
      user = build(:user, name: UserDeletion::FORMER_MEMBER_NAME, email_address: "deleted-1@deleted.invalid")
      expect(user.short_name).to eq("Former member")
    end
  end

  describe "#former_member?" do
    it "is true for a login UserDeletion anonymised" do
      account = create(:account)
      create(:user, :admin, account: account)
      coordinator = create(:user, :coordinator, account: account)
      Note.create!(event: create(:event, account: account), author: coordinator, body: "Parking is out back.")

      UserDeletion.new(coordinator).perform!

      expect(coordinator.reload).to be_former_member
    end

    it "is false for a real person, whatever their name" do
      expect(build(:user, name: UserDeletion::FORMER_MEMBER_NAME)).not_to be_former_member
    end
  end

  it "refuses to be destroyed out from under notes it wrote" do
    user = create(:user)
    Note.create!(event: create(:event), author: user, body: "Bring the banner.")

    expect { user.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect(User.exists?(user.id)).to be(true)
  end
end
