require "rails_helper"

RSpec.describe Event, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:title) }

    it "allows blank requester fields" do
      event = build(:event, requester_name: nil, requester_email: nil, requester_organization: nil)

      expect(event).to be_valid
    end

    it "requires ends_at after starts_at" do
      event = build(:event, starts_at: Time.zone.now, ends_at: Time.zone.now - 1.hour)

      expect(event).not_to be_valid
      expect(event.errors[:ends_at]).to include("must be after the start time")
    end
  end

  describe "#duration_minutes" do
    it "computes minutes between start and end" do
      event = build(:event, starts_at: Time.zone.parse("2026-08-01 09:00"), ends_at: Time.zone.parse("2026-08-01 11:30"))
      expect(event.duration_minutes).to eq(150)
    end
  end

  describe "#prep_starts_at and #teardown_ends_at" do
    it "pads the on-site window with prep and teardown time" do
      event = build(:event,
        starts_at: Time.zone.parse("2026-08-01 09:00"),
        ends_at: Time.zone.parse("2026-08-01 11:00"),
        prep_minutes: 45,
        teardown_minutes: 20)

      expect(event.prep_starts_at).to eq(Time.zone.parse("2026-08-01 08:15"))
      expect(event.teardown_ends_at).to eq(Time.zone.parse("2026-08-01 11:20"))
    end
  end

  describe "#weekend?" do
    it "is true for Saturday events" do
      expect(build(:event, :weekend)).to be_weekend
    end

    it "is false for weekday events" do
      event = build(:event, starts_at: Time.zone.parse("2026-08-03 09:00")) # a Monday
      expect(event).not_to be_weekend
    end
  end

  describe "#drive_time_minutes and #drive_distance_miles" do
    it "converts stored seconds and meters to display units" do
      event = build(:event, drive_time_seconds: 5400, drive_distance_meters: 80_467)

      expect(event.drive_time_minutes).to eq(90)
      expect(event.drive_distance_miles).to eq(50.0)
    end

    it "returns nil when not yet calculated" do
      event = build(:event, drive_time_seconds: nil, drive_distance_meters: nil)

      expect(event.drive_time_minutes).to be_nil
      expect(event.drive_distance_miles).to be_nil
    end
  end

  describe "#refresh_drive_time!" do
    it "persists the inbound and return legs from Mapbox" do
      event = create(:event)
      geometry = { "type" => "LineString", "coordinates" => [ [ -122.0247, 38.0116 ], [ -121.4944, 38.5816 ] ] }
      back = { "type" => "LineString", "coordinates" => [ [ -121.4944, 38.5816 ], [ -122.0247, 38.0116 ] ] }
      route = instance_double(Geocoding::DriveRoute, found?: true, distance_meters: 80_467, duration_seconds: 5400, geometry: geometry)
      return_route = instance_double(Geocoding::DriveRoute, found?: true, distance_meters: 81_000, duration_seconds: 6000, geometry: back)
      allow(Geocoding::DriveRoute).to receive(:new)
        .with(origin: event.account.office_location, destination: event.location, arrive_by: event.starts_at - Event::DRIVE_ARRIVAL_BUFFER)
        .and_return(route)
      allow(Geocoding::DriveRoute).to receive(:new)
        .with(origin: event.location, destination: event.account.office_location, depart_at: event.teardown_ends_at)
        .and_return(return_route)

      event.refresh_drive_time!

      expect(event.reload.drive_distance_meters).to eq(80_467)
      expect(event.drive_time_seconds).to eq(5400)
      expect(event.drive_route_geometry).to eq(geometry)
      expect(event.return_drive_distance_meters).to eq(81_000)
      expect(event.return_drive_time_seconds).to eq(6000)
      expect(event.return_drive_route_geometry).to eq(back)
    end

    it "leaves the event unchanged when Mapbox has no route" do
      event = create(:event)
      route = instance_double(Geocoding::DriveRoute, found?: false)
      allow(Geocoding::DriveRoute).to receive(:new).and_return(route)

      event.refresh_drive_time!

      expect(event.reload.drive_distance_meters).to be_nil
      expect(event.drive_route_geometry).to be_nil
    end

    it "does nothing when the account hasn't set a home office location yet" do
      account = create(:account, office_latitude: nil, office_longitude: nil)
      event = create(:event, account: account)
      expect(Geocoding::DriveRoute).not_to receive(:new)

      event.refresh_drive_time!

      expect(event.reload.drive_distance_meters).to be_nil
    end
  end

  describe "#requires_second_liaison?" do
    it "is true above the co-staffing attendee threshold" do
      create(:assignment_rule, key: "co_staffing_attendee_threshold", threshold: 500)
      expect(build(:event, estimated_attendees: 600)).to be_requires_second_liaison
      expect(build(:event, estimated_attendees: 200)).not_to be_requires_second_liaison
    end

    it "falls back to 500 when the rule isn't configured" do
      expect(build(:event, estimated_attendees: 501)).to be_requires_second_liaison
    end
  end

  describe "#assign_to!" do
    it "creates an assignment record, adds the liaison, and logs an activity" do
      event = create(:event)
      liaison = create(:liaison)
      admin = create(:user, :admin)

      expect {
        event.assign_to!(liaison, by: admin, assignment_method: :auto, score: 91.2, score_breakdown: { "drive_time" => 40 })
      }.to change(event.assignments, :count).by(1)
        .and change(event.activities, :count).by(1)

      event.reload
      expect(event.liaisons).to contain_exactly(liaison)
      expect(event).to be_assigned
      expect(event.assignments.last).to be_assignment_method_auto
    end

    it "supports co-staffing a large event with a second liaison" do
      event = create(:event, estimated_attendees: 600)
      lead = create(:liaison)
      co_liaison = create(:liaison)
      admin = create(:user, :admin)

      event.assign_to!(lead, by: admin)
      event.assign_to!(co_liaison, by: admin)

      expect(event.reload.liaisons).to contain_exactly(lead, co_liaison)
      expect(event).to be_co_staffed
      expect(event).to be_fully_staffed
    end
  end

  describe "#unassign!" do
    it "clears the liaison and logs an activity" do
      event = create(:event, :assigned)
      admin = create(:user, :admin)

      expect { event.unassign!(by: admin) }.to change(event.activities, :count).by(1)

      event.reload
      expect(event.liaisons).to be_empty
      expect(event).to be_unassigned
    end

    it "can remove just one liaison from a co-staffed event, leaving the other active" do
      event = create(:event)
      lead = create(:liaison)
      co_liaison = create(:liaison)
      admin = create(:user, :admin)
      event.assign_to!(lead, by: admin)
      event.assign_to!(co_liaison, by: admin)

      event.unassign!(by: admin, liaison: co_liaison)

      expect(event.reload.liaisons).to contain_exactly(lead)
      expect(event).to be_assigned
    end
  end

  describe "#reassign_to!" do
    it "swaps the active liaison for a new one" do
      event = create(:event, :assigned)
      original_liaison = event.liaisons.first
      new_liaison = create(:liaison)
      admin = create(:user, :admin)

      event.reassign_to!(new_liaison, by: admin)

      event.reload
      expect(event.liaisons).to contain_exactly(new_liaison)
      expect(event.assignments.where(liaison: original_liaison).last).not_to be_active
    end
  end

  describe "#complete!" do
    it "marks the event completed and logs an activity" do
      event = create(:event, :assigned)
      admin = create(:user, :admin)

      expect { event.complete!(by: admin) }.to change(event.activities, :count).by(1)
      expect(event.reload).to be_completed
    end
  end

  describe ".weekend" do
    it "returns only events occurring on a Saturday or Sunday" do
      weekend_event = create(:event, :weekend)
      weekday_event = create(:event, starts_at: Time.zone.parse("2026-08-03 09:00"), ends_at: Time.zone.parse("2026-08-03 11:00"))

      expect(Event.weekend).to include(weekend_event)
      expect(Event.weekend).not_to include(weekday_event)
    end
  end

  describe "associations" do
    it { is_expected.to belong_to(:previous_event).class_name("Event").optional }
    it { is_expected.to have_many(:next_events).class_name("Event").with_foreign_key(:previous_event_id).dependent(:nullify) }
    it { is_expected.to have_many(:hosts).through(:active_assignments).source(:user) }

    it "accepts photo attachments" do
      event = create(:event)
      event.photos.attach(io: StringIO.new("fake image"), filename: "booth.jpg", content_type: "image/jpeg")

      expect(event.photos).to be_attached
    end
  end

  describe "hosts and roles" do
    let(:event) { create(:event) }
    let(:admin) { create(:user, :admin, account: event.account) }
    let(:lead) { create(:liaison, account: event.account) }
    let(:co_liaison) { create(:liaison, account: event.account) }
    let(:coordinator) { create(:user, :coordinator, account: event.account) }

    it "makes the first host primary and later hosts secondary by default" do
      first = event.assign_to!(lead, by: admin)
      second = event.assign_to!(co_liaison, by: admin)

      expect(first.reload).to be_role_primary
      expect(second).to be_role_secondary
      expect(event.reload.primary_assignment).to eq(first)
      expect(event.secondary_assignments).to eq([ second ])
      expect(event.primary_host).to eq(lead.user)
    end

    it "assigns a plain account member (no liaison profile) as a host" do
      assignment = event.assign_to!(coordinator, by: admin)

      event.reload
      expect(assignment.liaison).to be_nil
      expect(event.hosts).to contain_exactly(coordinator)
      expect(event.liaisons).to be_empty
      expect(event).to be_assigned
    end

    it "routes a User with a liaison profile in this account through that liaison" do
      assignment = event.assign_to!(lead.user, by: admin)

      expect(assignment.liaison).to eq(lead)
      expect(event.reload.liaisons).to contain_exactly(lead)
    end

    it "rejects anything that isn't a Liaison or User" do
      expect { event.assign_to!(event, by: admin) }.to raise_error(ArgumentError)
    end

    it "demotes the existing primary when a new primary is assigned" do
      first = event.assign_to!(lead, by: admin)
      second = event.assign_to!(coordinator, by: admin, role: :primary)

      expect(first.reload).to be_role_secondary
      expect(second).to be_role_primary
      expect(event.reload.hosts).to contain_exactly(lead.user, coordinator)
    end

    it "records user_id and liaison_id in the activity meta" do
      event.assign_to!(lead, by: admin)
      event.assign_to!(coordinator, by: admin)

      metas = event.activities.where(action: "assigned").order(:id).map(&:meta)
      expect(metas.first).to include("liaison_id" => lead.id, "user_id" => lead.user_id, "role" => "primary")
      expect(metas.second).to include("user_id" => coordinator.id, "role" => "secondary")
      expect(metas.second).not_to have_key("liaison_id")
    end

    it "counts non-liaison hosts toward co-staffing" do
      event.update!(estimated_attendees: 600)
      event.assign_to!(lead, by: admin)
      event.assign_to!(coordinator, by: admin)

      expect(event.reload).to be_co_staffed
      expect(event).to be_fully_staffed
    end

    it "promotes the earliest secondary when the primary is unassigned" do
      event.assign_to!(lead, by: admin)
      second = event.assign_to!(co_liaison, by: admin)
      event.assign_to!(coordinator, by: admin)

      event.unassign!(by: admin, liaison: lead)

      expect(second.reload).to be_role_primary
      expect(event.reload.primary_host).to eq(co_liaison.user)
      expect(event.activities.where(action: "unassigned").last.meta).to include("user_id" => lead.user_id)
    end

    it "unassigns a non-liaison host via host:" do
      event.assign_to!(lead, by: admin)
      event.assign_to!(coordinator, by: admin)

      event.unassign!(by: admin, host: coordinator)

      expect(event.reload.hosts).to contain_exactly(lead.user)
    end

    it "reassign_to! with a role replaces only that role" do
      event.assign_to!(lead, by: admin)
      event.assign_to!(co_liaison, by: admin)

      event.reassign_to!(coordinator, by: admin, role: :primary)

      event.reload
      expect(event.primary_host).to eq(coordinator)
      expect(event.secondary_assignments.map(&:user)).to eq([ co_liaison.user ])
    end

    it "reassign_to! with no role replaces every host and makes the new one primary" do
      event.assign_to!(lead, by: admin)
      event.assign_to!(co_liaison, by: admin)

      event.reassign_to!(coordinator, by: admin)

      event.reload
      expect(event.hosts).to contain_exactly(coordinator)
      expect(event.primary_host).to eq(coordinator)
    end
  end

  describe "previous_event validation" do
    let(:event) { create(:event, starts_at: 3.days.from_now.change(hour: 10), ends_at: 3.days.from_now.change(hour: 12)) }

    it "accepts an earlier event in the same account" do
      earlier = create(:event, account: event.account, starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)
      event.previous_event = earlier

      expect(event).to be_valid
    end

    it "rejects itself" do
      event.previous_event = event

      expect(event).not_to be_valid
      expect(event.errors[:previous_event]).to include("can't be this event")
    end

    it "rejects an event from another account" do
      event.previous_event = create(:event, starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)

      expect(event).not_to be_valid
      expect(event.errors[:previous_event]).to include("must belong to the same account")
    end

    it "rejects an event that starts at or after this one" do
      event.previous_event = create(:event, account: event.account, starts_at: 4.days.from_now, ends_at: 4.days.from_now + 1.hour)

      expect(event).not_to be_valid
      expect(event.errors[:previous_event]).to include("must start before this event")
    end

    it "nullifies next events' link when the previous event is destroyed" do
      earlier = create(:event, account: event.account, starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)
      event.update!(previous_event: earlier)

      earlier.destroy!

      expect(event.reload.previous_event_id).to be_nil
    end
  end

  describe "return and total drive readers" do
    it "converts the return leg and sums both legs" do
      event = build(:event, drive_time_seconds: 1800, drive_distance_meters: 16_093,
                            return_drive_time_seconds: 2400, return_drive_distance_meters: 32_187)

      expect(event.return_drive_time_minutes).to eq(40)
      expect(event.return_drive_distance_miles).to eq(20.0)
      expect(event.total_drive_time_minutes).to eq(70)
      expect(event.total_drive_distance_miles).to eq(30.0)
    end

    it "treats a missing leg as zero" do
      event = build(:event, drive_time_seconds: 1800, drive_distance_meters: 16_093)

      expect(event.return_drive_time_minutes).to be_nil
      expect(event.total_drive_time_minutes).to eq(30)
      expect(event.total_drive_distance_miles).to eq(10.0)
    end

    it "is nil when neither leg is calculated" do
      event = build(:event)

      expect(event.total_drive_time_minutes).to be_nil
      expect(event.total_drive_distance_miles).to be_nil
    end
  end

  describe "travel day" do
    it "is a travel day when overnight is approved and a travel date is set" do
      event = build(:event, overnight_approved: true, travel_date: 1.week.from_now.to_date - 1)

      expect(event).to be_travel_day
    end

    it "clears travel_date when overnight isn't approved" do
      event = build(:event, overnight_approved: false, travel_date: Date.current)

      event.valid?

      expect(event.travel_date).to be_nil
      expect(event).not_to be_travel_day
    end

    it "titles the travel day with the primary host's name" do
      event = create(:event, title: "Redding Safety Fair")
      host = create(:user, :coordinator, account: event.account, name: "Pat Morales")
      event.assign_to!(host, by: create(:user, :admin, account: event.account))

      expect(event.reload.travel_day_title).to eq("Pat Morales travel to Redding Safety Fair")
    end

    it "falls back when there's no host" do
      expect(build(:event, title: "Redding Safety Fair").travel_day_title).to eq("Travel to Redding Safety Fair")
    end
  end
end
