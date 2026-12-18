require "rails_helper"

RSpec.describe "User deletions", type: :request do
  let(:native_headers) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }
  let(:account) { create(:account, name: "Sacramento Outreach") }
  let(:user) { create(:user, :admin, account: account) }

  it "requires signing in" do
    get new_user_deletion_path

    expect(response).to redirect_to(new_session_path)
  end

  describe "the confirmation page" do
    it "says what happens to each organization, with a native title and form signal" do
      coordinator = create(:user, :coordinator, account: account, name: "Robin Coordinator")
      sign_in_as user

      get new_user_deletion_path, headers: native_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Sacramento Outreach")
      expect(response.body).to include("#{coordinator.name} becomes its admin")
      expect(response.body).to include('data-native-navbar="Delete account"')
      expect(response.body).to include("data-native-form")
    end

    it "warns that an organization they're the only member of is deleted too" do
      sign_in_as user

      get new_user_deletion_path

      expect(response.body).to include("Deleted too, with all of its events")
      expect(response.body).not_to include("What stays with organizations you leave")
    end
  end

  describe "deleting" do
    it "deletes the account, signs out and lands on sign in" do
      sign_in_as user

      post user_deletion_path, params: { password: "password123" }, headers: native_headers

      expect(response).to redirect_to(new_session_path)
      expect(response).to have_http_status(:see_other)
      expect(flash[:notice]).to eq("Your account has been deleted.")
      expect(User.exists?(user.id)).to be(false)

      get map_path
      expect(response).to redirect_to(new_session_path)
    end

    it "changes nothing with the wrong password" do
      sign_in_as user

      post user_deletion_path, params: { password: "not-my-password" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("That password isn&#39;t right.")
      expect(User.exists?(user.id)).to be(true)
    end

    it "leaves a shared organization running for the people still in it" do
      other_admin = create(:user, :admin, account: account)
      sign_in_as user

      post user_deletion_path, params: { password: "password123" }

      expect(account.reload.users).to eq([ other_admin ])
    end
  end
end
