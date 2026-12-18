require "rails_helper"

# GET /events/:id/open - where a push notification (or an email) about an
# event takes someone who may be working in a different one of their
# organizations right now.
RSpec.describe "Event links", type: :request do
  let(:account_a) { create(:account, name: "USAN North") }
  let(:account_b) { create(:account, name: "USAN South") }
  let(:user) { create(:user, :coordinator, account: account_a) }
  let(:native) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

  before do
    create(:account_membership, user: user, account: account_b, role: :liaison)
    sign_in_as(user) # starts in account A, joined first
  end

  it "switches a member to the event's organization and shows the event" do
    event = create(:event, account: account_b, title: "South Expo")

    get open_event_path(event), headers: native

    expect(response).to redirect_to(event_path(event))
    expect(flash[:notice]).to eq("Switched to USAN South.")
    follow_redirect!(headers: native)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("South Expo")
  end

  it "goes straight to an event in the organization already open, switching nothing" do
    event = create(:event, account: account_a)

    get open_event_path(event)

    expect(response).to redirect_to(event_path(event))
    expect(flash[:notice]).to be_nil
  end

  it "404s for an event in an organization the person doesn't belong to, switching nothing" do
    stranger_event = create(:event, account: create(:account))

    get open_event_path(stranger_event)

    expect(response).to have_http_status(:not_found)
    get event_path(create(:event, account: account_a))
    expect(response).to have_http_status(:ok)
  end

  it "asks a signed-out visitor to sign in first" do
    delete session_path

    get open_event_path(create(:event, account: account_b))

    expect(response).to redirect_to(new_session_path)
  end
end
