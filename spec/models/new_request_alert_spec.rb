require "rails_helper"

RSpec.describe NewRequestAlert, :push_configured do
  let(:account) { create(:account) }
  let(:creator) { create(:user, :coordinator, account: account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:other_coordinator) { create(:user, :coordinator, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:event) do
    create(:event, account: account, title: "Safety Day", venue_name: "Grange Hall",
                   starts_at: Time.zone.local(2027, 3, 13, 10), ends_at: Time.zone.local(2027, 3, 13, 12))
  end

  it "alerts the account's coordinators and admins, but not its liaisons or the creator" do
    admin_phone = create(:push_device, owner: admin)
    coordinator_phone = create(:push_device, owner: other_coordinator)
    create(:push_device, owner: creator)
    create(:push_device, owner: liaison.user)
    create(:push_device, owner: create(:user, :admin)) # another account's admin

    expect { described_class.new(event, by: creator).deliver_later }
      .to push_job_matching(admin_phone, title: "New request: Safety Day", body: "Sat, Mar 13, 10:00 AM · Grange Hall · Needs a host",
                                         data: { path: "/events/#{event.id}/open" })
      .and push_job_matching(coordinator_phone, title: "New request: Safety Day")
      .and have_enqueued_job(ApplicationPushNotificationJob).exactly(2).times
  end

  it "stays quiet about an event created already staffed" do
    create(:push_device, owner: admin)
    event.assign_to!(liaison, by: creator)

    expect { described_class.new(event, by: creator).deliver_later }.not_to have_enqueued_job(ApplicationPushNotificationJob)
  end
end
