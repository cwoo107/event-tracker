# Photos on the event detail panel. A dedicated resource rather than the
# event form's `photos` param because has_many_attached assignment
# REPLACES the set - this appends (Event#add_photos) and removes one at a
# time. Responds with a Turbo Stream that swaps just the gallery
# (events/photos/_photos), so the rest of the panel is left alone.
#
# The file field direct-uploads to the storage service first (see
# _photos.html.erb), so params[:event][:photos] is normally signed blob
# ids; plain multipart files work the same way when JS is unavailable.
class Events::PhotosController < ApplicationController
  before_action :set_event

  def create
    new_photos = params.fetch(:event, {}).permit(photos: [])[:photos].to_a.compact_blank

    if new_photos.empty?
      respond_with_gallery(errors: [ "Choose at least one photo to upload." ], status: :unprocessable_content)
    else
      @event.add_photos(new_photos)
      if @event.save
        respond_with_gallery(notice: "#{helpers.pluralize(new_photos.size, "photo")} added.")
      else
        errors = @event.errors.messages_for(:photos).presence || @event.errors.full_messages
        @event.reload # drops the rejected, unsaved attachments
        respond_with_gallery(errors: errors, status: :unprocessable_content)
      end
    end
  end

  def destroy
    @event.photos.find(params[:id]).purge_later
    @event.reload
    respond_with_gallery(notice: "Photo removed.")
  end

  private

  def set_event
    @event = Current.account.events.with_attached_photos.find(params[:event_id])
  end

  def respond_with_gallery(errors: [], notice: nil, status: :ok)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@event, :photos),
                                                  partial: "events/photos/photos", locals: { event: @event, errors: errors, notice: notice }),
               status: status
      end
      format.html { redirect_to event_path(@event), errors.any? ? { alert: errors.to_sentence } : { notice: notice } }
    end
  end
end
