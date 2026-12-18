# Tells an event's hosts its start time moved. Call right after the save
# that may have moved it: it reads the change from the event's
# saved_change_to_starts_at, and does nothing when the time didn't change
# (most edits). Skips whoever made the change. Push only.
class RescheduleNotice
  attr_reader :event, :changed_by

  def initialize(event, by:)
    @event = event
    @changed_by = by
  end

  def deliver_later
    return unless rescheduled?

    recipients = event.hosts.where.not(id: changed_by&.id)
    push.deliver_later_to(recipients)
  end

  def push
    EventPush.new(event: event, title: "Rescheduled: #{event.title}", body: body)
  end

  private

  def rescheduled?
    event.saved_change_to_starts_at?
  end

  # "Now Sat, Mar 14, 1:00 PM (was 10:00 AM)" - the old date is only
  # repeated when it changed too.
  def body
    was, now = event.saved_change_to_starts_at
    was_label = was.to_date == now.to_date ? was.strftime("%-l:%M %p") : EventPush.time_label(was)
    "Now #{EventPush.time_label(now)} (was #{was_label})"
  end
end
