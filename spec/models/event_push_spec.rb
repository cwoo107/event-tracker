require "rails_helper"

RSpec.describe EventPush do
  let(:account) { create(:account, name: "USAN South") }
  let(:event) { create(:event, account: account, starts_at: Time.zone.local(2027, 3, 13, 10), ends_at: Time.zone.local(2027, 3, 13, 12)) }
  let(:user) { create(:user, :liaison_role, account: account) }
  let(:push) { described_class.new(event: event, title: "You're hosting Safety Day", body: "Sat, Mar 13, 10:00 AM") }

  describe "#deliver_later_to", :push_configured do
    # Through /open, so a tap lands on the event even when the app is
    # working in another of the person's organizations (EventLinksController).
    it "queues one delivery per device, deep-linked to the event" do
      iphone = create(:push_device, owner: user)
      ipad = create(:push_device, owner: user, name: "iPad")

      expect { push.deliver_later_to([ user ]) }
        .to push_job_matching(iphone, title: "You're hosting Safety Day", body: "Sat, Mar 13, 10:00 AM",
                                      data: { path: "/events/#{event.id}/open" }, thread_id: "event-#{event.id}")
        .and push_job_matching(ipad, title: "You're hosting Safety Day")
    end

    it "names the account for someone who belongs to more than one" do
      create(:account_membership, user: user, account: create(:account))
      device = create(:push_device, owner: user)

      expect { push.deliver_later_to([ user ]) }
        .to push_job_matching(device, body: "Sat, Mar 13, 10:00 AM · USAN South")
    end

    it "accepts a relation of recipients" do
      device = create(:push_device, :android, owner: user)

      expect { push.deliver_later_to(User.where(id: user.id)) }.to push_job_matching(device, title: "You're hosting Safety Day")
    end

    it "enqueues nothing for someone without the app" do
      expect { push.deliver_later_to([ user ]) }.not_to have_enqueued_job(ApplicationPushNotificationJob)
    end
  end

  it "enqueues nothing while push credentials aren't configured" do
    create(:push_device, owner: user)

    expect { push.deliver_later_to([ user ]) }.not_to have_enqueued_job(ApplicationPushNotificationJob)
  end

  describe ".place_label" do
    it "prefers the venue, then the city, then the address" do
      expect(described_class.place_label(build(:event, venue_name: "Grange Hall", city: "Elk Grove"))).to eq("Grange Hall")
      expect(described_class.place_label(build(:event, venue_name: "", city: "Elk Grove"))).to eq("Elk Grove")
      expect(described_class.place_label(build(:event, venue_name: nil, city: nil, address: "1 Main St"))).to eq("1 Main St")
    end
  end

  it "formats times the way people read them" do
    expect(described_class.time_label(Time.zone.local(2027, 3, 13, 14, 30))).to eq("Sat, Mar 13, 2:30 PM")
  end
end
