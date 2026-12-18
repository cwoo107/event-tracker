# Ticking an event's materials off one at a time, from the event screen in
# the app: a host in the parking lot taps each item as it goes into the
# car or onto the table. Which materials an event gets (and how many) is
# still the edit form's job; this only flips one row's checked state.
#
# Responds with a Turbo Stream that swaps just the checklist, so the tick
# lands instantly without reloading the screen or losing its scroll.
class Events::ChecklistItemsController < ApplicationController
  def update
    @event = Current.account.events.includes(event_material_items: :material_item).find(params[:event_id])
    item = @event.event_material_items.detect { |candidate| candidate.id.to_s == params[:id].to_s }
    raise ActiveRecord::RecordNotFound unless item

    if ActiveModel::Type::Boolean.new.cast(params[:checked])
      item.check!(by: Current.user)
    else
      item.uncheck!
    end

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@event, :checklist),
                                                  partial: "events/checklist", locals: { event: @event })
      end
      format.html { redirect_to event_path(@event) }
    end
  end
end
