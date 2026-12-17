require "rails_helper"

RSpec.describe "Google Calendar items", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }
  let(:modal) { { "Turbo-Frame" => "modal" } }
  let(:external) do
    create(:external_calendar_event, account: account, title: "Board meeting", location: "City Hall, Chico",
                                     description: "Bring slides<script>alert(1)</script>",
                                     starts_at: Time.zone.parse("2027-03-10 09:00"), ends_at: Time.zone.parse("2027-03-10 10:00"))
  end

  before { sign_in_as(admin) }

  it "shows the item's details in the pop-up with Open in Google and Convert to event" do
    get external_calendar_event_path(external), headers: modal

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('<turbo-frame id="modal">', 'id="modal_title"', "Board meeting", "City Hall, Chico")
    expect(response.body).to include("Wed, Mar 10 | 09:00–10:00", "Bring slides", "Open in Google Calendar", external.html_link)
    expect(response.body).to include("Convert to event", new_event_path(external_calendar_event_id: external.id))
    expect(response.body).not_to include("<script>alert")
  end

  it "describes multi-day all-day items" do
    external.update!(all_day: true, starts_at: Time.zone.parse("2027-03-10 00:00"), ends_at: Date.new(2027, 3, 12).in_time_zone.end_of_day)

    get external_calendar_event_path(external), headers: modal

    expect(response.body).to include("Wed, Mar 10 – Fri, Mar 12 | All day")
  end

  it "redirects to its month outside the pop-up" do
    get external_calendar_event_path(external)

    expect(response).to redirect_to(calendar_path(year: 2027, month: 3))
  end

  it "can't open another account's item" do
    other = create(:external_calendar_event, account: create(:account))

    get external_calendar_event_path(other), headers: modal

    expect(response).to have_http_status(:not_found)
  end
end
