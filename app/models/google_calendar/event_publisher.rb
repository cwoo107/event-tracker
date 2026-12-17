# App -> Google for one Event: makes the Google calendar match it.
#
# - Live event: upsert the Google event (events.google_event_id); if it
#   was deleted on the Google side, insert a fresh one.
# - Travel day (Event#travel_day?): upsert a separate all-day event on
#   travel_date (events.google_travel_event_id); delete it once the event
#   no longer has one.
# - Cancelled event: delete both from Google and forget their ids.
#
# Runs under a row lock on the event so two overlapping pushes (e.g. the
# create and the first assignment, enqueued back to back) can't both
# insert and leave a duplicate in Google - the second waits, reloads, and
# updates the id the first stored. Ids are written with update_columns, so
# publishing never re-triggers Event's push callbacks.
module GoogleCalendar
  class EventPublisher
    def initialize(event, client:)
      @event = event
      @client = client
    end

    def publish!
      @event.with_lock do
        if @event.cancelled?
          retract!
        else
          upsert(:google_event_id, EventPayload.new(@event).to_google)
          @event.travel_day? ? upsert(:google_travel_event_id, EventPayload.new(@event, kind: :travel).to_google) : delete(:google_travel_event_id)
        end
        @event.update_columns(google_synced_at: Time.current)
      end
    end

    private

    def retract!
      delete(:google_event_id)
      delete(:google_travel_event_id)
    end

    def upsert(column, google_event)
      existing_id = @event.public_send(column)
      saved =
        if existing_id
          begin
            @client.update_event(existing_id, google_event)
          rescue NotFound
            @client.insert_event(google_event)
          end
        else
          @client.insert_event(google_event)
        end
      @event.update_columns(column => saved.id) if saved.id != existing_id
    end

    def delete(column)
      google_event_id = @event.public_send(column)
      return unless google_event_id

      @client.delete_event(google_event_id)
      @event.update_columns(column => nil)
    end
  end
end
