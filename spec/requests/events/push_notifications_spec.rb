require "rails_helper"

# Which EventsController / Events::HostsController actions push to whom.
# The wording of each push is covered by its notice's model spec.
RSpec.describe "Event push notifications", :push_configured, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:coordinator) { create(:user, :coordinator, account: account) }
  let(:event_type) { create(:event_type, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:event) { create(:event, account: account, title: "Chico Dig Safe Day") }
  let(:liaison_phone) { create(:push_device, owner: liaison.user) }

  before do
    create(:assignment_setting, account: account)
    sign_in_as(admin)
  end

  def event_params
    {
      title: "Chico Dig Safe Day", event_type_id: event_type.id,
      starts_at: 1.week.from_now.change(hour: 10), ends_at: 1.week.from_now.change(hour: 12),
      prep_minutes: 30, teardown_minutes: 30, latitude: 39.7285, longitude: -121.8375, city: "Chico"
    }
  end

  describe "POST /events" do
    it "alerts the other coordinators when the event comes in with no host" do
      coordinator_phone = create(:push_device, owner: coordinator)

      expect { post events_path, params: { event: event_params } }
        .to push_job_matching(coordinator_phone, title: "New request: Chico Dig Safe Day")
    end

    it "tells the hosts picked on the form, and alerts nobody about a request" do
      create(:push_device, owner: coordinator)

      expect { post events_path, params: { event: event_params, primary_host_id: liaison.user.id } }
        .to push_job_matching(liaison_phone, title: "You're hosting Chico Dig Safe Day")
        .and have_enqueued_job(ApplicationPushNotificationJob).exactly(:once)
    end
  end

  it "pushes the assignment from the host picker along with the email" do
    expect { post event_hosts_path(event), params: { user_id: liaison.user.id, role: "primary" } }
      .to push_job_matching(liaison_phone, title: "You're hosting Chico Dig Safe Day")
      .and have_enqueued_mail(LiaisonMailer, :event_assigned)
  end

  it "tells a host removed from the host list" do
    assignment = event.assign_to!(liaison, by: admin)
    liaison_phone

    expect { delete event_host_path(event, assignment) }
      .to push_job_matching(liaison_phone, title: "Removed from Chico Dig Safe Day")
  end

  it "tells every host when the event is unassigned" do
    event.assign_to!(liaison, by: admin)
    liaison_phone

    expect { post unassign_event_path(event) }
      .to push_job_matching(liaison_phone, title: "Removed from Chico Dig Safe Day")
  end

  it "tells the replaced host and the new one on a reassignment" do
    event.assign_to!(liaison, by: admin)
    newcomer = create(:liaison, account: account)
    newcomer_phone = create(:push_device, owner: newcomer.user)
    liaison_phone

    expect { post assign_candidate_event_path(event), params: { liaison_id: newcomer.id } }
      .to push_job_matching(liaison_phone, title: "Removed from Chico Dig Safe Day")
      .and push_job_matching(newcomer_phone, title: "You're hosting Chico Dig Safe Day")
  end

  describe "PATCH /events/:id" do
    before do
      event.assign_to!(liaison, by: admin)
      liaison_phone
    end

    it "tells the hosts when the start time moves" do
      later = event.starts_at + 3.hours

      expect { patch event_path(event), params: { event: { starts_at: later, ends_at: later + 2.hours } } }
        .to push_job_matching(liaison_phone, title: "Rescheduled: Chico Dig Safe Day")
    end

    it "stays quiet about other edits" do
      expect { patch event_path(event), params: { event: { general_notes: "Park in lot B" } } }
        .not_to have_enqueued_job(ApplicationPushNotificationJob)
    end
  end
end
