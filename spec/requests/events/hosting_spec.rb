require "rails_helper"

# Host-related behavior of EventsController: hosts on the new-event form,
# auto-assign around non-liaison hosts, and lists showing non-liaison hosts.
RSpec.describe "Event hosting", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:coordinator) { create(:user, :coordinator, account: account, name: "Cora Coordinator") }
  let(:event_type) { create(:event_type, account: account) }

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

  describe "POST /events with hosts" do
    it "offers primary and secondary host pickers on the new form" do
      coordinator

      get new_event_path

      expect(response.body).to include('name="primary_host_id"', 'name="secondary_host_id"', "Cora Coordinator")
    end

    it "assigns the chosen primary and secondary hosts and emails both" do
      liaison = create(:liaison, account: account)

      expect {
        post events_path, params: { event: event_params, primary_host_id: coordinator.id, secondary_host_id: liaison.user.id }
      }.to have_enqueued_mail(LiaisonMailer, :event_assigned).twice

      event = Event.last
      expect(event.primary_host).to eq(coordinator)
      expect(event.secondary_assignments.map(&:liaison)).to eq([ liaison ])
      expect(event).to be_assigned
    end

    it "ignores a member of another account" do
      outsider = create(:user, :admin, account: create(:account))

      post events_path, params: { event: event_params, primary_host_id: outsider.id }

      expect(Event.last.active_assignments).to be_empty
    end

    it "creates an unhosted event when no host is picked" do
      post events_path, params: { event: event_params, primary_host_id: "", secondary_host_id: "" }

      expect(Event.last).to be_unassigned
    end
  end

  describe "POST /events/:id/auto_assign" do
    it "never picks a non-liaison member" do
      coordinator
      event = create(:event, account: account)

      post auto_assign_event_path(event)

      expect(event.reload.active_assignments).to be_empty
      expect(flash[:alert]).to include("No eligible liaison")
    end

    it "adds the liaison as secondary when a non-liaison already leads the event" do
      event = create(:event, account: account)
      event.assign_to!(coordinator, by: admin)
      liaison = create(:liaison, account: account)

      post auto_assign_event_path(event)

      event.reload
      expect(event.primary_host).to eq(coordinator)
      expect(event.secondary_assignments.map(&:liaison)).to eq([ liaison ])
    end

    it "doesn't re-pick a liaison already on the event" do
      event = create(:event, account: account)
      liaison = create(:liaison, account: account)
      event.assign_to!(liaison, by: admin)

      post auto_assign_event_path(event)

      expect(event.reload.active_assignments.size).to eq(1)
    end
  end

  describe "POST /events/:id/assign_candidate" do
    it "doesn't add a liaison who is already hosting a second time (a double-clicked Add)" do
      event = create(:event, account: account)
      liaison = create(:liaison, account: account)
      event.assign_to!(liaison, by: admin)

      expect {
        post assign_candidate_event_path(event), params: { liaison_id: liaison.id, mode: "add" }
      }.not_to have_enqueued_mail(LiaisonMailer, :event_assigned)

      expect(event.reload.active_assignments.size).to eq(1)
      expect(flash[:alert]).to include("already hosting")
    end
  end

  describe "GET /events/:id/candidates" do
    it "ranks liaisons only, never other team members" do
      coordinator
      liaison = create(:liaison, account: account)
      event = create(:event, account: account)

      get candidates_event_path(event)

      expect(response.body).to include(liaison.name)
      expect(response.body).not_to include("Cora Coordinator")
    end
  end

  describe "event lists" do
    it "shows a non-liaison host by name and neutral color in the sidebar rows" do
      event = create(:event, account: account, title: "Chico Dig Safe Day")
      event.assign_to!(coordinator, by: admin)

      get map_path

      expect(response.body).to include("--liaison-color: #{Assignment::NEUTRAL_HOST_COLOR}")
      expect(response.body).to include(">Cora</span>")
    end

    it "labels a non-liaison-hosted event with the host on the calendar" do
      event = create(:event, account: account, city: "Chico")
      event.assign_to!(coordinator, by: admin)

      get calendar_path(year: event.starts_at.year, month: event.starts_at.month)

      expect(response.body).to include("Cora — Chico")
    end

    it "shows a non-liaison-hosted upcoming event as hosted on the dashboard" do
      event = create(:event, account: account, starts_at: 3.days.from_now, ends_at: 3.days.from_now + 2.hours)
      event.assign_to!(coordinator, by: admin)

      get dashboard_path

      expect(response.body).to include('title="Cora Coordinator"')
    end
  end
end
