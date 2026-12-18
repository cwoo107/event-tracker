# Manual host management from the event detail panel: add any account
# member (liaison or not) as primary/secondary host, swap who's primary,
# or remove one host. Liaisons can still be picked through the ranked
# suggestions flow (EventsController#candidates); this is the route for
# everyone else. Every action redirects with the whole page (the forms use
# turbo_frame "_top") so sidebar rows and markers pick up the change too.
class Events::HostsController < ApplicationController
  before_action :set_event
  before_action :set_assignment, only: %i[update destroy]

  def create
    # Scoped to account members - Assignment doesn't check membership.
    user = Current.account.users.find(params[:user_id])
    assignment = @event.add_host!(user, by: Current.user, role: role_param)

    if assignment
      AssignmentAnnouncement.new(assignment).deliver_later
      redirect_to event_path(@event), notice: "#{assignment.host_name} added as #{assignment.role} host."
    else
      redirect_to event_path(@event), alert: "#{user.name} is already hosting this event."
    end
  end

  # Only "make primary" for now - the swap the detail panel offers.
  def update
    @event.promote_to_primary!(@assignment, by: Current.user) if role_param == :primary
    redirect_to event_path(@event)
  end

  def destroy
    @event.unassign!(by: Current.user, host: @assignment.user)
    HostRemovalNotice.new(@assignment, by: Current.user).deliver_later
    redirect_to event_path(@event)
  end

  private

  def set_event
    @event = Current.account.events.includes(active_assignments: [ :user, :liaison ]).find(params[:event_id])
  end

  def set_assignment
    @assignment = @event.active_assignments.detect { |a| a.id.to_s == params[:id].to_s }
    raise ActiveRecord::RecordNotFound unless @assignment
  end

  def role_param
    params[:role].presence_in(Assignment.roles.keys)&.to_sym
  end
end
