require "rails_helper"

RSpec.describe ApplicationPushDevice do
  describe ".deliverable" do
    let!(:iphone) { create(:push_device) }
    let!(:pixel) { create(:push_device, :android) }

    it "is empty while no push credentials are configured" do
      expect(described_class.deliverable).to be_empty
    end

    it "includes only devices on a configured platform" do
      allow(ApplicationPushNotification).to receive(:configured_platforms).and_return(%w[apple])

      expect(described_class.deliverable).to contain_exactly(iphone)
    end
  end

  describe "registering a token another user already holds" do
    it "takes the token over, so the previous owner stops getting pushes on that phone" do
      previous = create(:push_device, token: "shared")
      newcomer = create(:user)

      newcomer.push_devices.create!(token: "shared", platform: "apple")

      expect { previous.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(described_class.where(token: "shared").pluck(:owner_id)).to eq([ newcomer.id ])
    end

    it "leaves the user's other devices alone when a token is updated in place" do
      device = create(:push_device, token: "one")
      other = create(:push_device, owner: device.owner, token: "two")

      device.update!(name: "Renamed")

      expect(other.reload).to be_present
    end
  end

  describe "#push" do
    let(:device) { create(:push_device) }
    let(:notification) { ApplicationPushNotification.new(title: "Hi") }

    it "does nothing for a platform without credentials, rather than raising and retrying" do
      expect(ActionPushNative).not_to receive(:service_for)

      expect { device.push(notification) }.not_to raise_error
    end

    it "hands off to APNs/FCM when the platform is configured", :push_configured do
      service = instance_double(ActionPushNative::Service::Apns, push: true)
      allow(ActionPushNative).to receive(:service_for).with("apple", notification).and_return(service)

      device.push(notification)

      expect(service).to have_received(:push).with(notification)
      expect(notification.token).to eq(device.token)
    end

    it "destroys a device whose token Apple or Google reports as dead", :push_configured do
      service = instance_double(ActionPushNative::Service::Apns)
      allow(service).to receive(:push).and_raise(ActionPushNative::TokenError, "Unregistered")
      allow(ActionPushNative).to receive(:service_for).and_return(service)

      device.push(notification)

      expect(described_class.exists?(device.id)).to be(false)
    end
  end

  it "goes away with its user" do
    device = create(:push_device)

    device.owner.destroy!

    expect(described_class.exists?(device.id)).to be(false)
  end
end
