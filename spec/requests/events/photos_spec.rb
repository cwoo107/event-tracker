require "rails_helper"

RSpec.describe "Event photos", type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, :admin, account: account) }
  let(:event) { create(:event, account: account) }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }

  before do
    account.seed_defaults!
    sign_in_as(user)
  end

  def upload(name = "photo.jpg", content_type = "image/jpeg")
    fixture_file_upload(name, content_type)
  end

  describe "POST /events/:event_id/photos" do
    it "attaches several photos at once and re-renders the gallery" do
      post event_photos_path(event), params: { event: { photos: [ "", upload, upload("photo.png", "image/png") ] } },
                                     headers: turbo_stream

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include(%(target="photos_event_#{event.id}"))
      expect(event.reload.photos.count).to eq(2)
    end

    it "appends to the event's existing photos rather than replacing them" do
      event.photos.attach(upload)
      existing_id = event.photos.first.id

      post event_photos_path(event), params: { event: { photos: [ upload("photo.png", "image/png") ] } },
                                     headers: turbo_stream

      expect(event.reload.photos.count).to eq(2)
      expect(event.photos.map(&:id)).to include(existing_id)
    end

    it "attaches direct-uploaded blobs by signed id" do
      blob = ActiveStorage::Blob.create_and_upload!(io: file_fixture("photo.jpg").open, filename: "photo.jpg",
                                                    content_type: "image/jpeg")

      post event_photos_path(event), params: { event: { photos: [ blob.signed_id ] } }, headers: turbo_stream

      expect(event.reload.photos.blobs).to eq([ blob ])
    end

    it "rejects a non-image with 422, keeping the existing photos" do
      event.photos.attach(upload)

      post event_photos_path(event), params: { event: { photos: [ upload("notes.txt", "text/plain") ] } },
                                     headers: turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("notes.txt isn&#39;t a supported image")
      expect(event.reload.photos.count).to eq(1)
    end

    it "asks for a photo when nothing was chosen" do
      post event_photos_path(event), params: { event: { photos: [ "" ] } }, headers: turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Choose at least one photo")
    end

    it "redirects back to the event for a non-Turbo request" do
      post event_photos_path(event), params: { event: { photos: [ upload ] } }

      expect(response).to redirect_to(event_path(event))
      expect(event.reload.photos.count).to eq(1)
    end
  end

  describe "DELETE /events/:event_id/photos/:id" do
    it "removes just that photo" do
      event.photos.attach(upload, upload("photo.png", "image/png"))
      doomed, kept = event.photos.to_a

      delete event_photo_path(event, doomed), headers: turbo_stream

      expect(response).to have_http_status(:ok)
      expect(event.reload.photos.map(&:id)).to eq([ kept.id ])
    end
  end

  describe "the event form" do
    it "appends photos chosen on the edit form to the existing ones" do
      event.photos.attach(upload)

      patch event_path(event), params: { event: { title: "Renamed", photos: [ "", upload("photo.png", "image/png") ] } }

      expect(response).to redirect_to(event_path(event))
      expect(event.reload.title).to eq("Renamed")
      expect(event.photos.map { |photo| photo.filename.to_s }).to contain_exactly("photo.jpg", "photo.png")
    end

    it "leaves existing photos alone when the edit form has none chosen" do
      event.photos.attach(upload)

      patch event_path(event), params: { event: { title: "Renamed", photos: [ "" ] } }

      expect(event.reload.photos.count).to eq(1)
    end
  end

  describe "the detail panel" do
    it "shows the photo grid with thumbnails" do
      event.photos.attach(upload)

      get event_path(event)

      expect(response.body).to include("photos_event_#{event.id}")
      expect(response.body).to include("/rails/active_storage/representations/redirect/")
    end

    it "shows an empty state without photos" do
      get event_path(event)

      expect(response.body).to include("No photos from this event yet.")
    end
  end

  describe "tenant isolation" do
    let(:other_event) { create(:event, account: create(:account)) }

    it "404s when adding photos to another account's event" do
      post event_photos_path(other_event), params: { event: { photos: [ upload ] } }, headers: turbo_stream

      expect(response).to have_http_status(:not_found)
      expect(other_event.reload.photos).not_to be_attached
    end

    it "404s when deleting another account's photo, even through an own event's URL" do
      other_event.photos.attach(upload)
      other_photo = other_event.photos.first

      delete event_photo_path(other_event, other_photo), headers: turbo_stream
      expect(response).to have_http_status(:not_found)

      delete event_photo_path(event, other_photo), headers: turbo_stream
      expect(response).to have_http_status(:not_found)

      expect(other_event.reload.photos.count).to eq(1)
    end
  end
end
