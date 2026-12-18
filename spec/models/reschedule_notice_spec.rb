require "rails_helper"

RSpec.describe RescheduleNotice, :push_configured do
  let(:account) { create(:account) }
  let(:coordinator) { create(:user, :coordinator, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:event) do
    create(:event, account: account, title: "Safety Day",
                   starts_at: Time.zone.local(2027, 3, 13, 10), ends_at: Time.zone.local(2027, 3, 13, 12))
  end
  let!(:device) { create(:push_device, owner: liaison.user) }

  before { event.assign_to!(liaison, by: coordinator) }

  it "tells the hosts the new time, and the old one" do
    event.update!(starts_at: Time.zone.local(2027, 3, 13, 13), ends_at: Time.zone.local(2027, 3, 13, 15))

    expect { described_class.new(event, by: coordinator).deliver_later }
      .to push_job_matching(device, title: "Rescheduled: Safety Day", body: "Now Sat, Mar 13, 1:00 PM (was 10:00 AM)",
                                    data: { path: "/events/#{event.id}/open" })
  end

  it "repeats the old date when the day changed too" do
    event.update!(starts_at: Time.zone.local(2027, 3, 14, 10), ends_at: Time.zone.local(2027, 3, 14, 12))

    expect { described_class.new(event, by: coordinator).deliver_later }
      .to push_job_matching(device, body: "Now Sun, Mar 14, 10:00 AM (was Sat, Mar 13, 10:00 AM)")
  end

  it "does nothing when the start time didn't change" do
    event.update!(title: "Safety Day 2027")

    expect { described_class.new(event, by: coordinator).deliver_later }.not_to have_enqueued_job(ApplicationPushNotificationJob)
  end

  it "doesn't notify the host who moved it themselves" do
    event.update!(starts_at: Time.zone.local(2027, 3, 13, 13), ends_at: Time.zone.local(2027, 3, 13, 15))

    expect { described_class.new(event, by: liaison.user).deliver_later }.not_to have_enqueued_job(ApplicationPushNotificationJob)
  end
end
