class RequestsController < ApplicationController
  def index
    @requests = Current.account.events_awaiting_assignment.includes(:event_type).order(created_at: :desc)
  end
end
