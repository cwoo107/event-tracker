require "rails_helper"

RSpec.describe AssignmentReminder do
  let(:event) do
    create(:event, title: "Safety Day", venue_name: "Grange Hall",
                   starts_at: Time.zone.local(2027, 3, 13, 10), ends_at: Time.zone.local(2027, 3, 13, 12))
  end
  let(:assignment) { create(:assignment, event: event) }

  it "emails the reminder" do
    expect { described_class.new(assignment).deliver_later }
      .to have_enqueued_mail(LiaisonMailer, :event_reminder).with(assignment)
  end

  it "pushes the start time and place", :push_configured do
    device = create(:push_device, owner: assignment.user)

    expect { described_class.new(assignment).deliver_later }
      .to push_job_matching(device, title: "Tomorrow: Safety Day", body: "Starts 10:00 AM at Grange Hall.",
                                    data: { path: "/events/#{event.id}/open" })
  end

  it "adds when to leave once the drive time is known", :push_configured do
    event.update!(drive_time_seconds: 75.minutes.to_i) # 30m prep + 75m drive before 10:00
    device = create(:push_device, owner: assignment.user)

    expect { described_class.new(assignment).deliver_later }
      .to push_job_matching(device, body: "Starts 10:00 AM at Grange Hall. Leave by 8:15 AM.")
  end
end
