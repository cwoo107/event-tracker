require "rails_helper"

RSpec.describe HostRemovalNotice, :push_configured do
  let(:account) { create(:account) }
  let(:coordinator) { create(:user, :coordinator, account: account, name: "Cora Lee") }
  let(:event) do
    create(:event, account: account, title: "Safety Day",
                   starts_at: Time.zone.local(2027, 3, 13, 10), ends_at: Time.zone.local(2027, 3, 13, 12))
  end
  let(:liaison) { create(:liaison, account: account) }

  it "tells a removed host who took them off" do
    assignment = event.assign_to!(liaison, by: coordinator)
    device = create(:push_device, owner: liaison.user)
    event.unassign!(by: coordinator, host: liaison)

    expect { described_class.new(assignment, by: coordinator).deliver_later }
      .to push_job_matching(device, title: "Removed from Safety Day",
                                    body: "Sat, Mar 13, 10:00 AM. Cora L. took you off this event.",
                                    data: { path: "/events/#{event.id}/open" })
  end

  it "doesn't notify someone who removed themselves" do
    assignment = event.assign_to!(liaison, by: coordinator)
    create(:push_device, owner: liaison.user)
    event.unassign!(by: liaison.user, host: liaison)

    expect { described_class.new(assignment, by: liaison.user).deliver_later }
      .not_to have_enqueued_job(ApplicationPushNotificationJob)
  end

  it "doesn't notify someone who's still hosting" do
    assignment = event.assign_to!(liaison, by: coordinator)
    create(:push_device, owner: liaison.user)

    expect { described_class.new(assignment, by: coordinator).deliver_later }
      .not_to have_enqueued_job(ApplicationPushNotificationJob)
  end
end
