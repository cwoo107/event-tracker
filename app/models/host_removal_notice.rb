# Lets hosts know they've been taken off an event - by "Unassign",
# removing a host, or a reassignment to someone else - so a liaison
# doesn't drive out to something that's no longer theirs. Push only; there
# is no email for this.
#
# Takes the assignments as they were before the removal (the caller
# captures them, since Event#unassign! and #reassign_to! don't return
# them). Skips whoever did the removing, and anyone still hosting the
# event afterwards (a reassignment back to the same person).
class HostRemovalNotice
  attr_reader :assignments, :removed_by

  def initialize(assignments, by:)
    @assignments = Array(assignments)
    @removed_by = by
  end

  def deliver_later
    assignments.each do |assignment|
      next if assignment.user_id == removed_by&.id || still_hosting?(assignment)

      push_for(assignment.event).deliver_later_to([ assignment.user ])
    end
  end

  def push_for(event)
    EventPush.new(event: event, title: "Removed from #{event.title}", body: body_for(event))
  end

  private

  def still_hosting?(assignment)
    Assignment.active.exists?(event_id: assignment.event_id, user_id: assignment.user_id)
  end

  def body_for(event)
    who = removed_by ? "#{removed_by.short_name} took you off this event" : "You're no longer hosting this event"
    "#{EventPush.time_label(event.starts_at)}. #{who}."
  end
end
