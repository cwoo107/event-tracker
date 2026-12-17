require "rails_helper"

RSpec.describe Event, "photos" do
  let(:event) { create(:event) }

  def upload(name, content_type)
    Rack::Test::UploadedFile.new(file_fixture(name), content_type)
  end

  describe "validations" do
    it "accepts JPEG and PNG photos" do
      event.photos.attach(upload("photo.jpg", "image/jpeg"), upload("photo.png", "image/png"))

      expect(event).to be_valid
    end

    it "rejects a file that isn't an image, naming it" do
      event.photos.attach(upload("notes.txt", "text/plain"))

      expect(event).not_to be_valid
      expect(event.errors[:photos].first).to include("notes.txt isn't a supported image")
    end

    it "rejects a photo over the size limit" do
      event.photos.attach(upload("photo.jpg", "image/jpeg"))
      event.photos.first.blob.byte_size = Event::MAX_PHOTO_SIZE + 1

      expect(event).not_to be_valid
      expect(event.errors[:photos].first).to include("photo.jpg is larger than 15 MB")
    end

    it "rejects more than the maximum number of photos" do
      blobs = Array.new(Event::MAX_PHOTOS + 1) do
        ActiveStorage::Blob.create_and_upload!(io: file_fixture("photo.jpg").open, filename: "photo.jpg",
                                              content_type: "image/jpeg")
      end
      event.photos = blobs

      expect(event).not_to be_valid
      expect(event.errors[:photos]).to include("limit reached - keep it to #{Event::MAX_PHOTOS} or fewer")
    end
  end

  describe "#add_photos" do
    it "appends to the existing photos instead of replacing them" do
      event.photos.attach(upload("photo.jpg", "image/jpeg"))
      original_attachment_id = event.photos.first.id

      event.add_photos([ "", upload("photo.png", "image/png") ])
      event.save!

      expect(event.reload.photos.map(&:filename).map(&:to_s)).to contain_exactly("photo.jpg", "photo.png")
      expect(event.photos.map(&:id)).to include(original_attachment_id)
    end

    it "is a no-op given only blanks" do
      event.photos.attach(upload("photo.jpg", "image/jpeg"))

      event.add_photos([ "" ])
      event.save!

      expect(event.reload.photos.count).to eq(1)
    end
  end
end
