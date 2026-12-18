require "rails_helper"

RSpec.describe "Material items", type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, :admin, account: account) }

  describe "authorization" do
    it "blocks a non-admin" do
      coordinator = create(:user)
      create(:account_membership, user: coordinator, account: account, role: :coordinator)
      sign_in_as(coordinator)

      post material_items_path, params: { material_item: { name: "Koozies" } }

      expect(response).to redirect_to(root_path)
    end
  end

  describe "create" do
    it "adds a new material item" do
      sign_in_as(admin)

      expect {
        post material_items_path, params: { material_item: { name: "Koozies" } }
      }.to change(account.material_items, :count).by(1)

      expect(response).to redirect_to(account_users_path)
    end

    # The catalog lives in its own turbo frame, so the redirect back renders
    # only that frame - without the layout's toast.
    it "confirms the addition with a toast inside the frame in the app" do
      sign_in_as(admin)
      ios_app = { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" }

      post material_items_path, params: { material_item: { name: "Koozies" } }, headers: ios_app
      get account_users_path, headers: ios_app.merge("Turbo-Frame" => "material_items_frame")

      toasts = Nokogiri::HTML(response.body).css("[data-native-toast]")
      expect(toasts.map { |toast| toast["data-native-toast-message"] }).to eq([ "Koozies added." ])
    end

    it "toasts once on a full page load in the app" do
      sign_in_as(admin)
      ios_app = { "User-Agent" => "Ruby Native iOS/1.0/1 iOS/26.0/23A RubyNative/0.21.4" }

      post material_items_path, params: { material_item: { name: "Koozies" } }, headers: ios_app
      get account_users_path, headers: ios_app

      expect(Nokogiri::HTML(response.body).css("[data-native-toast]").size).to eq(1)
    end

    it "shows a duplicate name error inline within the frame" do
      create(:material_item, account: account, name: "Koozies")
      sign_in_as(admin)

      expect {
        post material_items_path, params: { material_item: { name: "Koozies" } }
      }.not_to change(account.material_items, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('id="material_items_frame"')
      expect(response.body).to include("Name has already been taken")
    end
  end

  describe "update" do
    it "toggles active" do
      material_item = create(:material_item, account: account, active: true)
      sign_in_as(admin)

      patch material_item_path(material_item), params: { active: "false" }

      expect(material_item.reload).not_to be_active
    end
  end

  describe "destroy" do
    it "removes an unused material item" do
      material_item = create(:material_item, account: account)
      sign_in_as(admin)

      expect { delete material_item_path(material_item) }.to change(MaterialItem, :count).by(-1)
    end

    it "refuses to delete one still referenced by events, inline in the frame" do
      material_item = create(:material_item, account: account)
      event = create(:event, account: account)
      create(:event_material_item, event: event, material_item: material_item)
      sign_in_as(admin)

      expect { delete material_item_path(material_item) }.not_to change(MaterialItem, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('id="material_items_frame"')
      expect(response.body).to include("is used by existing events")
    end
  end
end
