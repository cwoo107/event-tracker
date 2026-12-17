require "rails_helper"

RSpec.describe "Event hosts", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:event) { create(:event, account: account) }
  let(:liaison) { create(:liaison, account: account) }
  let(:coordinator) { create(:user, :coordinator, account: account, name: "Cora Coordinator") }

  before { sign_in_as(admin) }

  describe "POST /events/:event_id/hosts" do
    it "assigns a non-liaison member as primary host and emails them" do
      expect {
        post event_hosts_path(event), params: { user_id: coordinator.id, role: "primary" }
      }.to have_enqueued_mail(LiaisonMailer, :event_assigned)

      expect(response).to redirect_to(event_path(event))
      assignment = event.reload.primary_assignment
      expect(assignment.user).to eq(coordinator)
      expect(assignment.liaison).to be_nil
      expect(event).to be_assigned
    end

    it "adds a secondary host alongside the primary" do
      event.assign_to!(liaison, by: admin)

      post event_hosts_path(event), params: { user_id: coordinator.id, role: "secondary" }

      event.reload
      expect(event.primary_host).to eq(liaison.user)
      expect(event.secondary_assignments.map(&:user)).to eq([ coordinator ])
    end

    it "demotes the current primary when a new primary is picked" do
      event.assign_to!(liaison, by: admin)

      post event_hosts_path(event), params: { user_id: coordinator.id, role: "primary" }

      event.reload
      expect(event.primary_host).to eq(coordinator)
      expect(event.secondary_assignments.map(&:user)).to eq([ liaison.user ])
    end

    it "routes a liaison picked from the list through their liaison profile" do
      post event_hosts_path(event), params: { user_id: liaison.user.id, role: "primary" }

      expect(event.reload.liaisons).to eq([ liaison ])
    end

    it "refuses someone who's already hosting" do
      event.assign_to!(coordinator, by: admin)

      expect {
        post event_hosts_path(event), params: { user_id: coordinator.id, role: "secondary" }
      }.not_to change(Assignment, :count)
      expect(flash[:alert]).to include("already hosting")
    end

    it "won't assign a user from another account" do
      outsider = create(:user, :admin, account: create(:account))

      post event_hosts_path(event), params: { user_id: outsider.id, role: "primary" }

      expect(response).to have_http_status(:not_found)
      expect(event.reload.active_assignments).to be_empty
    end
  end

  describe "PATCH /events/:event_id/hosts/:id" do
    it "makes a secondary host the primary" do
      first = event.assign_to!(liaison, by: admin)
      second = event.assign_to!(coordinator, by: admin)

      patch event_host_path(event, second), params: { role: "primary" }

      expect(response).to redirect_to(event_path(event))
      expect(second.reload).to be_role_primary
      expect(first.reload).to be_role_secondary
    end
  end

  describe "DELETE /events/:event_id/hosts/:id" do
    it "removes just that host and promotes the secondary" do
      first = event.assign_to!(coordinator, by: admin)
      second = event.assign_to!(liaison, by: admin)

      delete event_host_path(event, first)

      expect(first.reload).not_to be_active
      expect(second.reload).to be_role_primary
      expect(event.reload).to be_assigned
    end

    it "404s for an assignment on another event" do
      other = create(:event, account: account)
      assignment = other.assign_to!(coordinator, by: admin)

      delete event_host_path(event, assignment)

      expect(response).to have_http_status(:not_found)
      expect(assignment.reload).to be_active
    end
  end

  describe "detail panel" do
    it "shows every host with their role, liaison extras only for liaisons, and the picker" do
      liaison.update!(home_city: "Chico")
      event.assign_to!(coordinator, by: admin)
      event.assign_to!(liaison, by: admin)

      get event_path(event)

      body = response.body
      expect(body).to include("Cora Coordinator", liaison.name)
      expect(body).to include("Primary host", "Secondary host")
      expect(body).to include("based Chico")
      expect(body).to include(Assignment::NEUTRAL_HOST_COLOR, liaison.color)
      expect(body).to include("Make primary", "Remove")
      expect(body).to include(event_hosts_path(event))
      expect(body).to include("Other team members")
    end

    it "offers auto-assign and the picker when nobody's hosting" do
      coordinator

      get event_path(event)

      expect(response.body).to include("Auto-assign", "hosting this one yet.", "Cora Coordinator")
    end
  end
end
