require "rails_helper"

# Active Storage's own controllers (config/initializers/active_storage.rb):
# creating direct-upload blobs and serving stored files both need a
# signed-in session - Rails ships them open to anyone.
RSpec.describe "Active Storage authentication", type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, :admin, account: account) }
  let(:file) { file_fixture("photo.jpg") }
  let(:blob_params) do
    { blob: { filename: "photo.jpg", byte_size: file.size, content_type: "image/jpeg",
              checksum: OpenSSL::Digest::MD5.base64digest(file.read) } }
  end

  describe "POST /rails/active_storage/direct_uploads" do
    it "refuses a signed-out request without creating a blob" do
      expect {
        post rails_direct_uploads_path, params: blob_params, as: :json
      }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:unauthorized)
    end

    it "creates the blob for a signed-in user" do
      sign_in_as(user)

      expect {
        post rails_direct_uploads_path, params: blob_params, as: :json
      }.to change(ActiveStorage::Blob, :count).by(1)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("signed_id", "direct_upload")
    end

    it "refuses a blob larger than an event photo may be" do
      sign_in_as(user)
      blob_params[:blob][:byte_size] = Event::MAX_PHOTO_SIZE + 1

      expect {
        post rails_direct_uploads_path, params: blob_params, as: :json
      }.not_to change(ActiveStorage::Blob, :count)

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "serving a stored photo" do
    let(:event) { create(:event, account: account) }

    before { event.photos.attach(io: file.open, filename: "photo.jpg", content_type: "image/jpeg") }

    it "sends a signed-out visitor to sign in instead of the file" do
      get rails_blob_path(event.photos.first)

      expect(response).to redirect_to(new_session_path)
    end

    it "serves the file to a signed-in user" do
      sign_in_as(user)

      get rails_blob_path(event.photos.first)

      expect(response).to have_http_status(:redirect)
      expect(response.location).to include("/rails/active_storage/disk/")
    end
  end
end
