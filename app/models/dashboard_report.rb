class DashboardReport
  LiaisonRow = Struct.new(:liaison, :ytd_count, :annual_target, :weekly_count, :weekend_count,
                           :drive_hours, :miles, :risk, keyword_init: true)

  RANGES = %w[fy quarter last30].freeze

  def initialize(account:, range: "fy", reference_date: Date.current, pool: nil)
    @account = account
    @range = RANGES.include?(range) ? range : "fy"
    @reference_date = reference_date
    @pool = (pool || account.liaisons.active).includes(:user).to_a
  end

  def range
    @range
  end

  def range_label
    { "fy" => "FY #{@reference_date.year}", "quarter" => "Q#{(@reference_date.month / 3.0).ceil}",
      "last30" => "Last 30 days" }.fetch(@range)
  end

  def since
    case @range
    when "quarter" then quarter_start
    when "last30" then @reference_date - 30.days
    else year_start
    end
  end

  def open_requests_count
    @account.events_awaiting_assignment.count
  end

  def assigned_this_week_count
    @account.events.in_week_of(@reference_date).assigned.count
  end

  def total_this_week_count
    @account.events.in_week_of(@reference_date).count
  end

  # Average driving per event across every leg it involves (inbound plus
  # return to HQ when the trip ends there), over events with at least one
  # leg calculated.
  def average_drive_minutes
    seconds = @account.events.counted_toward_load.where(starts_at: since..@reference_date)
                      .where("events.drive_time_seconds IS NOT NULL OR events.return_drive_time_seconds IS NOT NULL")
                      .average("COALESCE(events.drive_time_seconds, 0) + COALESCE(events.return_drive_time_seconds, 0)")
    return 0 if seconds.nil?

    (seconds / 60.0).round
  end

  def weekend_event_count
    @account.events.counted_toward_load.weekend.where(starts_at: since..@reference_date).count
  end

  def risk_assessment
    @risk_assessment ||= RiskAssessment.new(account: @account, pool: @pool, reference_date: @reference_date)
  end

  # Sorted highest-YTD-count first, matching the mockup's per-liaison table.
  def liaison_rows
    @liaison_rows ||= @pool.map do |liaison|
      LiaisonRow.new(
        liaison: liaison,
        ytd_count: liaison.event_count(since..@reference_date),
        annual_target: liaison.annual_target(@reference_date.year),
        weekly_count: liaison.events_in_week(@reference_date).count,
        weekend_count: liaison.weekend_count(since..@reference_date),
        drive_hours: liaison.drive_hours(since..@reference_date).round,
        miles: liaison.miles(since..@reference_date).round,
        risk: risk_assessment.for(liaison)
      )
    end.sort_by { |row| -row.ytd_count }
  end

  # One point per week for the trailing `weeks` weeks - the org-wide
  # equivalent of a single liaison's weekly_pacing_history.
  def weekly_pacing_series(weeks: 12)
    target = @pool.size * AssignmentSetting.for(@account).weekly_target

    Array.new(weeks) do |i|
      week_start = @reference_date.to_date.beginning_of_week - (weeks - 1 - i).weeks
      count = @account.events.in_week_of(week_start).counted_toward_load.count
      { week_start: week_start, count: count, over_target: count > target }
    end
  end

  # Simplified against the original mockup's per-county breakdown: grouped
  # by each liaison's own home region rather than mapping every event's
  # county to a region (that mapping doesn't exist in the schema), so this
  # reads as "how much load is each region's liaison carrying" rather than
  # "where did events in this region actually happen."
  #
  # Superseded by #events_by_region below - liaisons aren't currently
  # being assigned regions, so grouping by Liaison#region would mostly
  # bucket everyone into "Unmapped." Left in place (unused by the
  # dashboard view) rather than deleted, since re-enabling region
  # assignment later would make this meaningful again without needing to
  # be rebuilt.
  def geographic_coverage
    liaison_rows.group_by { |row| row.liaison.region }
                .sort_by { |region, _| region.to_s }
  end

  # Where events are actually happening, via RegionLookup rather than
  # Liaison#region - answers a different question than the method above,
  # and works regardless of whether liaisons have regions on file.
  def events_by_region
    @account.events.where(starts_at: since..@reference_date).where.not(status: :cancelled)
            .group_by { |event| RegionLookup.for(event) || "Unmapped" }
            .transform_values(&:count)
            .sort_by { |_, count| -count }
  end

  # Cancelled events aren't coming up for anyone - left in, they'd read
  # as "Unassigned".
  def upcoming_events(limit: 8)
    @account.events.upcoming.in_next_days(30).where.not(status: :cancelled).includes(:liaisons, active_assignments: [ :user, :liaison ]).order(:starts_at).limit(limit)
  end

  def burnout_watch
    risk_assessment.flagged
  end

  private

  def year_start
    Date.new(@reference_date.year, 1, 1)
  end

  def quarter_start
    quarter = ((@reference_date.month - 1) / 3) + 1
    Date.new(@reference_date.year, ((quarter - 1) * 3) + 1, 1)
  end
end
