class CalendarController < ApplicationController
  include ModalFrame

  # day: the date whose agenda the phone layout lists under its grid
  # (tapping a day reloads just that layout's turbo frame with it).
  def index
    @today = TodayBriefing.local_now.to_date
    year = params[:year].presence&.to_i || @today.year
    month = params[:month].presence&.to_i || @today.month

    @calendar = CalendarMonth.new(account: Current.account, year: year, month: month, liaison: params[:liaison])
    @agenda = @calendar.agenda_cell(requested_day, today: @today)
    @liaisons = Current.account.liaisons.active.includes(:user).order(:region)
  end

  # GET /calendar/2026-10-14 - every entry on one day, for the pop-up
  # behind a cell's "+N more". Outside the pop-up it's just that month.
  def day
    date = Date.iso8601(params[:date])
    # Outside the pop-up (a shared link, or the app, which has no pop-up)
    # the month stands in for it, opened on this day's agenda.
    unless modal_frame_request?
      return redirect_to calendar_path(year: date.year, month: date.month, day: date.iso8601, liaison: params[:liaison].presence)
    end

    @calendar = CalendarMonth.new(account: Current.account, year: date.year, month: date.month, liaison: params[:liaison])
    @cell = @calendar.cell_for(date)
  rescue Date::Error
    raise ActiveRecord::RecordNotFound
  end

  private

  def requested_day
    Date.iso8601(params[:day].to_s)
  rescue Date::Error
    nil
  end
end
