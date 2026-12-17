# Mixed into Active Storage's own controllers (see
# config/initializers/active_storage.rb), which Rails ships open to
# anyone: without it a signed-out visitor could create direct-upload
# blobs (and so write to the storage bucket), or open any photo whose
# permanent URL leaked (a forwarded link, browser history).
#
# Same session check as every app page. A signed-out file request is sent
# to sign in (and back to the file after); a direct upload, a JSON call
# from the upload script, just gets 401.
#
# Direct uploads are also capped at the largest file the app accepts
# (Event::MAX_PHOTO_SIZE): the blob is created - and the storage URL
# signed for its declared size - before any model validation runs, so an
# oversized upload would otherwise land in the bucket regardless.
module ActiveStorageAuthentication
  extend ActiveSupport::Concern

  # A concern dependency (not an include inside `included`), so
  # Authentication sits below this module and #request_authentication
  # here wins.
  include Authentication

  MAX_DIRECT_UPLOAD_SIZE = Event::MAX_PHOTO_SIZE

  included do
    before_action :limit_direct_upload_size, if: :direct_upload?
  end

  private

  # Authentication#request_authentication, but with the app's route
  # helper spelled out - Active Storage's controllers don't include them.
  def request_authentication
    return head(:unauthorized) if direct_upload?

    session[:return_to_after_authenticating] = request.url
    redirect_to Rails.application.routes.url_helpers.new_session_path
  end

  def direct_upload?
    is_a?(ActiveStorage::DirectUploadsController)
  end

  def limit_direct_upload_size
    return if params.dig(:blob, :byte_size).to_i <= MAX_DIRECT_UPLOAD_SIZE

    render json: { error: "File is larger than #{ActiveSupport::NumberHelper.number_to_human_size(MAX_DIRECT_UPLOAD_SIZE)}" },
           status: :unprocessable_content
  end
end
