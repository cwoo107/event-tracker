# Tells an account's coordinators and admins - the people who triage the
# Requests list - that a new event is waiting for a host. Only for events
# created with nobody assigned: one created already staffed isn't a
# request, so most events never trigger this. The creator is skipped.
# Push only.
class NewRequestAlert
  attr_reader :event, :created_by

  def initialize(event, by:)
    @event = event
    @created_by = by
  end

  def deliver_later
    return unless event.unassigned?

    push.deliver_later_to(recipients)
  end

  def recipients
    event.account.users
         .where(account_memberships: { role: %i[admin coordinator] })
         .where.not(id: created_by&.id)
  end

  def push
    EventPush.new(event: event, title: "New request: #{event.title}", body: body)
  end

  private

  def body
    [ EventPush.time_label(event.starts_at), EventPush.place_label(event), "Needs a host" ].compact_blank.join(" · ")
  end
end
