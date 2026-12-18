require "rails_helper"

RSpec.describe "Privacy policy", type: :request do
  let(:native_headers) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

  it "is public, with a native title and the account deletion steps Google Play asks for" do
    get privacy_path, headers: native_headers

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('data-native-navbar="Privacy policy"')
    expect(response.body).to include("Delete your account")
    expect(response.body).to include(new_user_deletion_path)
  end

  it "is reachable signed in too" do
    account = create(:account)
    sign_in_as create(:user, :coordinator, account: account)

    get privacy_path

    expect(response).to have_http_status(:ok)
  end

  it "shows a contact email only once one is configured" do
    get privacy_path
    expect(response.body).not_to include("mailto:")

    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("PRIVACY_CONTACT_EMAIL").and_return("privacy@usan.example")
    get privacy_path
    expect(response.body).to include("mailto:privacy@usan.example")
  end
end
