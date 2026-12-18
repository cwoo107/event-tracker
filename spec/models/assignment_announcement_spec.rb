require "rails_helper"

RSpec.describe AssignmentAnnouncement do
  let(:account) { create(:account) }
  let(:event) do
    create(:event, account: account, title: "Safety Day", venue_name: "Grange Hall",
                   starts_at: Time.zone.local(2027, 3, 13, 10), ends_at: Time.zone.local(2027, 3, 13, 12))
  end
  let(:assignment) { create(:assignment, event: event) }

  it "emails the host" do
    expect { described_class.new(assignment).deliver_later }
      .to have_enqueued_mail(LiaisonMailer, :event_assigned).with(assignment)
  end

  it "pushes to the host's devices", :push_configured do
    device = create(:push_device, owner: assignment.user)

    expect { described_class.new(assignment).deliver_later }
      .to push_job_matching(device, title: "You're hosting Safety Day", body: "Sat, Mar 13, 10:00 AM · Grange Hall",
                                    data: { path: "/events/#{event.id}/open" })
  end

  it "says co-hosting for a secondary host", :push_configured do
    create(:assignment, :primary, event: event)
    secondary = create(:assignment, :secondary, event: event)
    device = create(:push_device, owner: secondary.user)

    expect { described_class.new(secondary).deliver_later }
      .to push_job_matching(device, title: "You're co-hosting Safety Day")
  end

  it "doesn't push to someone who assigned themselves, but still emails them", :push_configured do
    self_assigned = create(:assignment, event: event)
    self_assigned.update!(assigned_by: self_assigned.user)
    create(:push_device, owner: self_assigned.user)

    expect { described_class.new(self_assigned).deliver_later }
      .to have_enqueued_mail(LiaisonMailer, :event_assigned)
      .and not_have_enqueued_job(ApplicationPushNotificationJob)
  end
end
