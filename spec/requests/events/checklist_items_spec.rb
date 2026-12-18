require "rails_helper"

RSpec.describe "Ticking off an event's materials", type: :request do
  let(:account) { create(:account) }
  let(:liaison_user) { create(:user, :liaison_role, account: account) }
  let(:event) { create(:event, account: account) }
  let(:item) { create(:event_material_item, event: event, material_item: create(:material_item, account: account, name: "Shovel flags"), checked: false) }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }

  before { sign_in_as(liaison_user) }

  it "ticks an item, recording who, and swaps just the checklist" do
    patch event_checklist_item_path(event, item), params: { checked: "true" }, headers: turbo_stream

    expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    expect(response.body).to include(%(target="checklist_event_#{event.id}"), "Shovel flags", "1 of 1")
    expect(item.reload).to have_attributes(checked: true, checked_by: liaison_user)
    expect(item.checked_at).to be_present
  end

  it "unticks an item" do
    item.check!(by: liaison_user)

    patch event_checklist_item_path(event, item), params: { checked: "false" }, headers: turbo_stream

    expect(item.reload).to have_attributes(checked: false, checked_by: nil, checked_at: nil)
    expect(response.body).to include("0 of 1")
  end

  it "redirects back to the event without Turbo" do
    patch event_checklist_item_path(event, item), params: { checked: "true" }

    expect(response).to redirect_to(event_path(event))
  end

  it "can't touch another event's items or another account's events" do
    other_item = create(:event_material_item, event: create(:event, account: account), material_item: item.material_item)
    patch event_checklist_item_path(event, other_item), params: { checked: "true" }
    expect(response).to have_http_status(:not_found)

    foreign = create(:event_material_item)
    patch event_checklist_item_path(foreign.event, foreign), params: { checked: "true" }
    expect(response).to have_http_status(:not_found)
    expect(foreign.reload.checked).to be(false)
  end

  it "asks a signed-out visitor to sign in" do
    delete session_path

    patch event_checklist_item_path(event, item), params: { checked: "true" }

    expect(response).to redirect_to(new_session_path)
    expect(item.reload.checked).to be(false)
  end
end
