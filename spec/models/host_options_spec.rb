require "rails_helper"

RSpec.describe HostOptions, type: :model do
  let(:account) { create(:account) }
  let!(:liaison) { create(:liaison, account: account, user: create(:user, :liaison_role, account: account, name: "Lee Liaison")) }
  let!(:coordinator) { create(:user, :coordinator, account: account, name: "Cora Coordinator") }
  let!(:admin) { create(:user, :admin, account: account, name: "Ada Admin") }

  it "lists every account member, liaisons separately from other team members" do
    options = described_class.new(account: account)

    expect(options.liaison_users).to eq([ liaison.user ])
    expect(options.other_users).to eq([ admin, coordinator ])
    expect(options.grouped).to eq([
      [ "Liaisons", [ [ "Lee Liaison", liaison.user.id ] ] ],
      [ "Other team members", [ [ "Ada Admin", admin.id ], [ "Cora Coordinator", coordinator.id ] ] ]
    ])
  end

  it "leaves out people from other accounts" do
    outsider = create(:user, :admin, account: create(:account))

    expect(described_class.new(account: account).other_users).not_to include(outsider)
  end

  it "leaves out anyone already hosting the event and drops empty groups" do
    event = create(:event, account: account)
    event.assign_to!(liaison, by: admin)

    grouped = described_class.new(account: account, event: event.reload).grouped

    expect(grouped.map(&:first)).to eq([ "Other team members" ])
  end

  it "treats a member whose liaison profile is inactive as another team member" do
    liaison.update!(active: false)

    expect(described_class.new(account: account).liaison_users).to be_empty
  end
end
