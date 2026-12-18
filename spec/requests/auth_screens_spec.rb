require "rails_helper"

# The signed-out screens are the app's first screen (no tab bar yet), so
# beyond working on the web they carry the in-app presentation signals and
# never land a native user on the marketing page.
RSpec.describe "Auth screens", type: :request do
  let(:ios_app) { { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" } }

  describe "the home page" do
    it "sends a signed-out app user to sign in, not the marketing page (App Store 4.2.2)" do
      get root_path, headers: ios_app

      expect(response).to redirect_to(new_session_path)
    end

    it "sends a signed-in app user to Today, the first tab" do
      sign_in_as(create(:user, :coordinator))

      get root_path, headers: ios_app

      expect(response).to redirect_to(today_path)
    end

    it "still shows the marketing page to signed-out browsers" do
      get root_path

      expect(response).to have_http_status(:ok)
    end

    it "still sends signed-in browsers to the map" do
      sign_in_as(create(:user, :coordinator))

      get root_path

      expect(response).to redirect_to(map_path)
    end
  end

  {
    "sign in" => -> { new_session_path },
    "sign up" => -> { new_registration_path },
    "forgot password" => -> { new_password_path }
  }.each do |screen, path|
    describe screen do
      it "renders as an undismissable form modal in the app" do
        get instance_exec(&path), headers: ios_app

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("data-native-form")
        expect(response.body).to include('data-native-presentation="modal"')
        expect(response.body).to include('data-native-dismissible="false"')
        expect(response.headers["Native-Presentation"]).to eq("modal")
      end

      it "blanks the navbar title once, rather than showing the page's whole <title>" do
        get instance_exec(&path), headers: ios_app

        navbars = Nokogiri::HTML(response.body).css("[data-native-navbar]")
        expect(navbars.size).to eq(1)
        expect(navbars.first["data-native-navbar-title"]).to eq("false")
      end

      it "carries the brand and a privacy policy link that stays inside the modal" do
        get instance_exec(&path)

        expect(response.body).to include("811 Know what&#39;s below.")
        expect(response.body).to match(%r{<a data-native-presentation="modal" class="[^"]*" href="/privacy">Privacy policy</a>})
      end
    end
  end

  describe "set a new password" do
    it "blanks the navbar title like the other signed-out screens" do
      get edit_password_path(create(:user).password_reset_token), headers: ios_app

      navbars = Nokogiri::HTML(response.body).css("[data-native-navbar]")
      expect(navbars.size).to eq(1)
      expect(navbars.first["data-native-navbar-title"]).to eq("false")
    end
  end

  describe "sign in" do
    it "sets up the fields for password managers and the iOS keyboard" do
      get new_session_path, headers: ios_app

      expect(response.body).to include('autocomplete="username"')
      expect(response.body).to include('autocapitalize="none"')
      expect(response.body).to include('enterkeyhint="next"')
      expect(response.body).to include('autocomplete="current-password"')
      expect(response.body).to include('enterkeyhint="go"')
    end

    it "links to sign up and forgot password" do
      get new_session_path

      expect(response.body).to include(%(href="#{new_registration_path}"))
      expect(response.body).to include(%(href="#{new_password_path}"))
    end
  end

  describe "sign up" do
    it "explains what went wrong when the signup is invalid" do
      post registration_path, params: {
        account: { name: "" },
        user: { name: "Jamie", email_address: "jamie@example.com", password: "password123" }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Name can&#39;t be blank")
    end
  end

  describe "reset password" do
    it "renders the new-password form as an app form page" do
      user = create(:user, :coordinator)

      get edit_password_path(user.generate_token_for(:password_reset)), headers: ios_app

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("data-native-form")
      expect(response.body).to include('autocomplete="new-password"')
    end
  end

  describe "new organization (signed in)" do
    it "is a form page, presented as a modal by its /new URL" do
      sign_in_as(create(:user, :coordinator))

      get new_account_path, headers: ios_app

      expect(response.body).to include("data-native-form")
      expect(response.body).to include('data-native-navbar="New organization"')
      expect(response.body).not_to include('data-native-dismissible="false"')
    end
  end
end
