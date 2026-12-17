class CalendarController < ApplicationController
  include ModalFrame

  def index
    today = Date.current
    year = params[:year].presence&.to_i || today.year
    month = params[:month].presence&.to_i || today.month

    @calendar = CalendarMonth.new(account: Current.account, year: year, month: month, liaison: params[:liaison])
    @liaisons = Current.account.liaisons.active.includes(:user).order(:region)
  end

  # GET /calendar/2026-10-14 - every entry on one day, for the pop-up
  # behind a cell's "+N more". Outside the pop-up it's just that month.
  def day
    date = Date.iso8601(params[:date])
    return redirect_to calendar_path(year: date.year, month: date.month, liaison: params[:liaison].presence) unless modal_frame_request?

    @calendar = CalendarMonth.new(account: Current.account, year: date.year, month: date.month, liaison: params[:liaison])
    @cell = @calendar.cell_for(date)
  rescue Date::Error
    raise ActiveRecord::RecordNotFound
  end
end
