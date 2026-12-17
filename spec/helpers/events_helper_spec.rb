require "rails_helper"

RSpec.describe EventsHelper, type: :helper do
  let(:event) { create(:event) }
  let(:admin) { create(:user, :admin, account: event.account) }

  describe "#marker_style" do
    it "rings an assigned event in a non-liaison host's neutral color" do
      event.assign_to!(create(:user, :coordinator, account: event.account), by: admin)

      style = helper.marker_style(event.reload)

      expect(style.border).to eq(Assignment::NEUTRAL_HOST_COLOR)
      expect(style.fill).to eq(EventsHelper::NEUTRAL_MARKER_FILL)
    end

    it "uses the primary host's color, not the first liaison's" do
      liaison = create(:liaison, account: event.account)
      event.assign_to!(liaison, by: admin)
      event.assign_to!(create(:user, :coordinator, account: event.account), by: admin, role: :primary)

      expect(helper.marker_style(event.reload).border).to eq(Assignment::NEUTRAL_HOST_COLOR)
    end

    it "fills a completed event with the host color" do
      liaison = create(:liaison, account: event.account)
      event.assign_to!(liaison, by: admin)
      event.complete!(by: admin)

      expect(helper.marker_style(event.reload).fill).to eq(liaison.color)
    end

    it "stays white for an unassigned event" do
      expect(helper.marker_style(event).fill).to eq("#ffffff")
    end
  end

  describe "#event_host_first_name" do
    it "is the lead host's first name, or nil" do
      expect(helper.event_host_first_name(event)).to be_nil

      event.assign_to!(create(:user, :coordinator, account: event.account, name: "Cora Coordinator"), by: admin)

      expect(helper.event_host_first_name(event.reload)).to eq("Cora")
    end
  end

  describe "#host_role_label" do
    it "names the role" do
      expect(helper.host_role_label(build(:assignment, role: :primary))).to eq("Primary host")
      expect(helper.host_role_label(build(:assignment, role: :secondary))).to eq("Secondary host")
    end
  end
end
