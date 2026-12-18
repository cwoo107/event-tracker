require "rails_helper"

RSpec.describe UserDeletion do
  include ActiveSupport::Testing::TimeHelpers

  let(:account) { create(:account) }

  def past_event(account)
    create(:event, account: account, status: :completed, starts_at: 2.weeks.ago.change(hour: 10),
                   ends_at: 2.weeks.ago.change(hour: 12))
  end

  describe "an organization the person is the only member of" do
    it "is deleted along with everything in it, and the login is destroyed outright" do
      user = create(:user, :admin, account: account)
      event = create(:event, account: account)
      Note.create!(event: event, author: user, body: "Requester wants 200 flyers.")

      described_class.new(user).perform!

      expect(Account.exists?(account.id)).to be(false)
      expect(Event.exists?(event.id)).to be(false)
      expect(User.exists?(user.id)).to be(false)
    end

    it "is listed as deleted before anything happens" do
      user = create(:user, :admin, account: account)

      expect(described_class.new(user).organizations_deleted).to eq([ account ])
    end
  end

  describe "an organization other people still use" do
    let(:admin) { create(:user, :admin, account: account) }

    it "keeps the organization and only removes this person's membership" do
      admin
      coordinator = create(:user, :coordinator, account: account)

      described_class.new(coordinator).perform!

      expect(Account.exists?(account.id)).to be(true)
      expect(account.users.reload).to eq([ admin ])
      expect(admin.account_memberships.sole).to be_admin
      expect(User.exists?(coordinator.id)).to be(false)
    end

    it "makes the longest-standing coordinator admin when the last admin leaves" do
      admin
      earliest = create(:user, :coordinator, account: account)
      create(:user, :coordinator, account: account)
      deletion = described_class.new(admin)

      expect(deletion.departures.sole.successor).to eq(earliest)

      deletion.perform!

      expect(earliest.account_memberships.find_by!(account: account)).to be_admin
      expect(account.account_memberships.admin.count).to eq(1)
    end

    it "hands over to nobody when another admin remains" do
      admin
      create(:user, :admin, account: account)
      coordinator = create(:user, :coordinator, account: account)
      deletion = described_class.new(admin)

      expect(deletion.departures.sole.successor).to be_nil
      expect(deletion.departures.sole).not_to be_leaves_without_admin

      deletion.perform!

      expect(coordinator.account_memberships.sole).to be_coordinator
    end

    it "never promotes a liaison, leaving the organization without an admin instead" do
      admin
      liaison = create(:liaison, account: account)
      deletion = described_class.new(admin)

      expect(deletion.departures.sole).to be_leaves_without_admin

      deletion.perform!

      expect(Account.exists?(account.id)).to be(true)
      expect(liaison.user.account_memberships.sole).to be_liaison
      expect(account.account_memberships.admin).to be_empty
    end

    it "deletes a sole-member organization while leaving a shared one, in one go" do
      own_account = create(:account)
      admin
      user = create(:user, :coordinator, account: account)
      create(:account_membership, user: user, account: own_account, role: :admin)
      deletion = described_class.new(user)

      expect(deletion.organizations_deleted).to eq([ own_account ])

      deletion.perform!

      expect(Account.exists?(own_account.id)).to be(false)
      expect(Account.exists?(account.id)).to be(true)
    end
  end

  describe "history in an organization that remains" do
    let!(:admin) { create(:user, :admin, account: account) }
    let(:liaison) { create(:liaison, account: account, home_city: "Elk Grove", skills: [ "Spanish" ]) }
    let(:user) { liaison.user }

    it "keeps hosted events, attributed to an anonymous former member who can't sign in" do
      original_email = user.email_address
      assignment = create(:assignment, event: past_event(account), liaison: liaison)

      described_class.new(user).perform!

      expect(assignment.reload.user.name).to eq(UserDeletion::FORMER_MEMBER_NAME)
      expect(assignment.user.email_address).to end_with("@deleted.invalid")
      expect(assignment.user.job_title).to be_nil
      expect(User.authenticate_by(email_address: original_email, password: "password123")).to be_nil
      expect(create(:user, email_address: original_email)).to be_persisted
    end

    it "keeps the liaison profile for reports but deactivated and stripped of personal details" do
      create(:assignment, event: past_event(account), liaison: liaison)
      create(:liaison_time_off, liaison: liaison)
      create(:liaison_load_hold, liaison: liaison)

      described_class.new(user).perform!

      liaison.reload
      expect(liaison).not_to be_active
      expect(liaison.home_city).to be_nil
      expect(liaison.region).to be_nil
      expect(liaison.skills).to be_empty
      expect(liaison.liaison_time_offs).to be_empty
      expect(liaison.liaison_load_holds).to be_empty
      expect(user.reload.account_memberships).to be_empty
    end

    it "destroys a liaison profile with no history along with the login" do
      liaison

      described_class.new(user).perform!

      expect(Liaison.exists?(liaison.id)).to be(false)
      expect(User.exists?(user.id)).to be(false)
    end

    it "releases upcoming events they were hosting back to the triage queue" do
      upcoming = create(:event, account: account)
      upcoming.assign_to!(liaison, by: admin)

      described_class.new(user).perform!

      upcoming.reload
      expect(upcoming).to be_unassigned
      expect(upcoming.active_assignments).to be_empty
      expect(upcoming.activities.recent_first.first.action).to eq("unassigned")
    end

    # Event times are wall-clock (see TodayBriefing.local_now): at 17:00 UTC
    # it's 09:00 in California, so a 14:00 event is still to come and one
    # running 08:00-10:00 is happening now - neither may be left with an
    # anonymous host.
    it "releases events later today and in progress by the local clock, not UTC" do
      travel_to Time.utc(2026, 12, 18, 17, 0) do
        later_today = create(:event, account: account, starts_at: Time.utc(2026, 12, 18, 14), ends_at: Time.utc(2026, 12, 18, 16))
        in_progress = create(:event, account: account, starts_at: Time.utc(2026, 12, 18, 8), ends_at: Time.utc(2026, 12, 18, 10))
        finished = create(:event, account: account, starts_at: Time.utc(2026, 12, 18, 6), ends_at: Time.utc(2026, 12, 18, 8))
        [ later_today, in_progress, finished ].each { |event| event.assign_to!(liaison, by: admin) }

        described_class.new(user).perform!

        expect(later_today.reload).to be_unassigned
        expect(in_progress.reload).to be_unassigned
        expect(finished.reload).to be_assigned
      end
    end

    it "promotes the remaining secondary host on an upcoming co-hosted event" do
      upcoming = create(:event, account: account)
      upcoming.assign_to!(liaison, by: admin)
      co_host = create(:liaison, account: account)
      upcoming.assign_to!(co_host, by: admin, role: :secondary)

      described_class.new(user).perform!

      expect(upcoming.reload).to be_assigned
      expect(upcoming.active_assignments.sole.liaison).to eq(co_host)
      expect(upcoming.active_assignments.sole).to be_role_primary
    end

    it "keeps notes on events, attributed to the former member" do
      coordinator = create(:user, :coordinator, account: account)
      note = Note.create!(event: create(:event, account: account), author: coordinator, body: "Confirmed parking.")

      described_class.new(coordinator).perform!

      expect(note.reload.author.name).to eq(UserDeletion::FORMER_MEMBER_NAME)
    end

    it "keeps the event log's host rows working for the former member" do
      create(:assignment, event: past_event(account), liaison: liaison)

      described_class.new(user).perform!

      log = EventLog.new(account: account)
      expect(log.host_rows.map(&:name)).to include(UserDeletion::FORMER_MEMBER_NAME)
    end
  end

  describe "everything tied to the login itself" do
    let!(:admin) { create(:user, :admin, account: account) }
    let(:user) { create(:user, :coordinator, account: account) }

    it "ends every session and forgets every push device" do
      user.sessions.create!(account: account)
      user.push_devices.create!(platform: "apple", token: "device-token") if user.respond_to?(:push_devices)

      described_class.new(user).perform!

      expect(Session.where(user_id: user.id)).to be_empty
      expect(ApplicationPushDevice.where(owner_id: user.id)).to be_empty if defined?(ApplicationPushDevice)
    end

    it "clears who-last-changed attributions but keeps the organization's Google Calendar connection" do
      connection = create(:google_calendar_connection, account: account, connected_by: user)
      item = create(:event_material_item, event: create(:event, account: account), checked_by: user)

      described_class.new(user).perform!

      expect(connection.reload.connected_by).to be_nil
      expect(item.reload.checked_by).to be_nil
    end

    it "changes nothing when any step fails" do
      create(:assignment, :non_liaison_host, event: past_event(account), user: user)
      deletion = described_class.new(user)
      allow(user).to receive(:update!).and_raise(ActiveRecord::RecordInvalid)

      expect { deletion.perform! }.to raise_error(ActiveRecord::RecordInvalid)

      expect(user.reload.account_memberships).to be_present
      expect(user.name).not_to eq(UserDeletion::FORMER_MEMBER_NAME)
    end
  end
end
