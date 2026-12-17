# Pop-ups (shared/_modal.html.erb) are a <dialog> wrapping
# <turbo-frame id="modal">: any link or form with data-turbo-frame="modal"
# loads into it. This lets one action serve both the full page and the
# pop-up without a second set of actions:
#
# - A request made by the modal frame gets the :modal variant, so
#   `show.html+modal.erb` (wrapped in turbo_frame_tag "modal") is picked
#   over the full-page template, including for 422 re-renders.
# - On a successful save, #close_modal_and_refresh closes the pop-up by
#   refreshing the page it was opened from (a Turbo Stream "refresh"), so
#   whatever the save changed shows up there. No return_to URL, so
#   nothing to whitelist and no open redirect.
module ModalFrame
  extend ActiveSupport::Concern

  FRAME_ID = "modal".freeze

  included do
    before_action :set_modal_variant
    helper_method :modal_frame_request?
  end

  private

  def modal_frame_request?
    turbo_frame_request_id == FRAME_ID
  end

  def set_modal_variant
    request.variant = :modal if modal_frame_request?
  end

  # request_id: nil - by default the refresh carries this request's id,
  # and Turbo ignores refreshes caused by the page's own recent requests.
  def close_modal_and_refresh
    render turbo_stream: turbo_stream.refresh(request_id: nil)
  end
end
