require "rails_helper"

RSpec.describe LiaisonMailer, type: :mailer do
  describe "#event_reminder" do
    let(:account) { create(:account) }
    let(:assignment) { create(:assignment, event: event) }
    let(:event) do
      create(:event, account: account, starts_at: 1.day.from_now.change(hour: 10),
                      ends_at: 1.day.from_now.change(hour: 12), venue_name: "Grange Hall", city: "Elk Grove")
    end
    let(:mail) { described_class.event_reminder(assignment) }

    it "addresses the liaison with a subject naming the event" do
      expect(mail.to).to eq([ assignment.liaison.email_address ])
      expect(mail.subject).to include(event.title)
      expect(mail.subject).to include("tomorrow")
    end

    it "addresses a non-liaison host directly" do
      host_assignment = create(:assignment, :non_liaison_host, event: event)
      host_mail = described_class.event_reminder(host_assignment)

      expect(host_mail.to).to eq([ host_assignment.user.email_address ])
      expect(host_mail.text_part.body.to_s).to include(host_assignment.user.name.split.first)
    end

    it "includes a Google Maps driving directions link to the event" do
      expect(mail.html_part.body.to_s).to include(ERB::Util.html_escape(event.google_maps_directions_url))
      expect(mail.text_part.body.to_s).to include(event.google_maps_directions_url)
    end

    # Through /open (EventLinksController), so the link works even while the
    # host is signed in to another of their organizations.
    it "links to the event by way of its organization-switching link, in both mails" do
      link = "/events/#{event.id}/open"

      [ mail, described_class.event_assigned(assignment) ].each do |message|
        expect(message.html_part.body.to_s).to match(%r{href="https?://[^"]+#{link}"})
        expect(message.text_part.body.to_s).to match(%r{View this event: https?://\S+#{link}$})
      end
    end

    it "lists the event's location and arrival time" do
      expect(mail.html_part.body.to_s).to include("Grange Hall")
      expect(mail.html_part.body.to_s).to include(event.prep_starts_at.strftime("%-I:%M %p"))
    end

    it "brands the from name and footer with the account's own name" do
      expect(mail["from"].value).to eq("#{account.name} Event Tracker <notifications@usanmarketing.org>")
      expect(mail.html_part.body.to_s).to include(account.name)
      expect(mail.html_part.body.to_s).not_to include("USAN")
    end

    it "spells out the drive out, the drive back, and the total" do
      event.update!(drive_time_seconds: 3600, drive_distance_meters: 80_467,
                    return_drive_time_seconds: 3900, return_drive_distance_meters: 80_467)

      expect(mail.text_part.body.to_s).to include("Drive from Headquarters: 60m (50.0mi)")
      expect(mail.text_part.body.to_s).to include("Drive back to HQ: 65m (50.0mi)")
      expect(mail.text_part.body.to_s).to include("Total driving, HQ and back: 125m (100.0mi)")
      expect(mail.html_part.body.to_s).to include("Total driving")
    end

    it "names the next stop instead of a drive back when the trip continues" do
      event.update!(drive_time_seconds: 3600)
      create(:event, account: account, title: "Livermore Fair", previous_event: event,
                     starts_at: event.starts_at + 4.hours, ends_at: event.starts_at + 5.hours)

      expect(mail.text_part.body.to_s).to include("Then on to: Livermore Fair")
      expect(mail.text_part.body.to_s).not_to include("Drive back to HQ")
    end

    context "without an office location on the account" do
      let(:account) { create(:account, office_latitude: nil, office_longitude: nil) }

      it "still links directions, just without an origin" do
        expect(event.google_maps_directions_url).not_to include("origin=")
        expect(mail.html_part.body.to_s).to include("Get driving directions")
      end
    end
  end
end
