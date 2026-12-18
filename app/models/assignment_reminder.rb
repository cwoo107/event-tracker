# The day-before nudge for one host's assignment: the reminder email
# (LiaisonMailer#event_reminder) and a push to the native app. Marking it
# sent (Assignment#reminder_sent_at) is SendEventRemindersJob's job, so a
# rerun never repeats either.
class AssignmentReminder
  attr_reader :assignment

  def initialize(assignment)
    @assignment = assignment
  end

  def deliver_later
    LiaisonMailer.event_reminder(assignment).deliver_later
    push.deliver_later_to([ assignment.user ])
  end

  def push
    EventPush.new(event: event, title: "Tomorrow: #{event.title}", body: body)
  end

  private

  def event
    assignment.event
  end

  # "Starts 10:00 AM at Grange Hall. Leave by 8:15 AM." - the departure
  # time only once a drive time has been worked out for the event.
  def body
    starts = "Starts #{event.starts_at.strftime('%-l:%M %p')}"
    place = EventPush.place_label(event)
    sentence = place.present? ? "#{starts} at #{place}." : "#{starts}."
    return sentence unless event.drive_time_minutes

    "#{sentence} Leave by #{event.implied_departure_time.strftime('%-l:%M %p')}."
  end
end
