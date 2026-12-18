# Tells a host they've been put on an event: the assignment email
# (LiaisonMailer#event_assigned) and a push to the native app.
#
# The push is skipped when someone assigns themselves ("Assign this event
# to me") - they're looking at the event already. The email still goes,
# as before: it's the record of the assignment with the full details.
class AssignmentAnnouncement
  attr_reader :assignment

  def initialize(assignment)
    @assignment = assignment
  end

  def deliver_later
    LiaisonMailer.event_assigned(assignment).deliver_later
    push.deliver_later_to([ assignment.user ]) unless self_assigned?
  end

  def push
    EventPush.new(event: event, title: title, body: body)
  end

  private

  def event
    assignment.event
  end

  def title
    assignment.role_secondary? ? "You're co-hosting #{event.title}" : "You're hosting #{event.title}"
  end

  def body
    [ EventPush.time_label(event.starts_at), EventPush.place_label(event) ].compact_blank.join(" · ")
  end

  def self_assigned?
    assignment.assigned_by_id == assignment.user_id
  end
end
