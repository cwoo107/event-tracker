# The dashboard's event log: every event in a reporting period, narrowed
# by host, event type, and status, with the period's totals - what a
# board report is printed from (see EventLog::PdfDocument).
#
#   log = EventLog.new(account: Current.account, params: params)
#   log.events      # chronological, hosts and type preloaded
#   log.totals      # one SQL query over the whole period
#   log.host_rows   # per-host workload
#
# Host/type/status filtering is EventFilter's (so "Unassigned" and
# non-liaison hosts mean the same thing here as on the events screen);
# the period is a ReportingPeriod.
#
# Every event is listed, but totals only count *hosted* events (assigned
# or completed - Event.counted_toward_load), matching the liaison
# workload figures elsewhere: an unassigned or cancelled event wasn't
# driven to, so its miles and attendance aren't the organization's.
# Drive figures sum each event's inbound and return legs, so a chained
# HQ -> A -> B -> HQ trip counts every mile once.
class EventLog
  FILTER_KEYS = %i[type status liaison].freeze
  METERS_PER_MILE = 1609.344
  DRIVE_METERS_SQL = "COALESCE(events.drive_distance_meters, 0) + COALESCE(events.return_drive_distance_meters, 0)".freeze
  DRIVE_SECONDS_SQL = "COALESCE(events.drive_time_seconds, 0) + COALESCE(events.return_drive_time_seconds, 0)".freeze
  WEEKEND_SQL = "EXTRACT(ISODOW FROM events.starts_at) IN (6, 7)".freeze

  # The columns RegionLookup reads, without instantiating an Event.
  Place = Data.define(:state, :county, :city)

  Totals = Struct.new(:events, :hosted, :completed, :unassigned, :cancelled, :attendance, :miles,
                      :drive_minutes, :weekend, :overnight, keyword_init: true) do
    def drive_hours
      (drive_minutes / 60.0).round
    end
  end

  # liaison is nil for an account member hosting without a Liaison profile.
  HostRow = Struct.new(:user_id, :name, :color, :liaison, :events, :weekend, :miles, :drive_minutes, keyword_init: true) do
    def drive_hours
      (drive_minutes / 60.0).round
    end
  end

  attr_reader :account, :period, :filter, :generated_at

  def initialize(account:, params: {}, reference_date: Date.current, generated_at: Time.current)
    @account = account
    @period = ReportingPeriod.new(params, reference_date: reference_date)
    @filter = EventFilter.new(account: account, params: filter_params(params), default_timeframe: "all")
    @generated_at = generated_at
  end

  # Earliest first, with what a log row reads (type, hosts) preloaded.
  def events
    @events ||= scope.order(:starts_at, :id).to_a
  end

  def totals
    @totals ||= begin
      row = aggregate_scope.pick(*totals_sql)
      Totals.new(
        events: row[0], hosted: row[1], completed: row[2], unassigned: row[3], cancelled: row[4],
        attendance: row[5].to_i, miles: (row[6].to_f / METERS_PER_MILE).round,
        drive_minutes: (row[7].to_f / 60).round, weekend: row[8], overnight: row[9]
      )
    end
  end

  # [[name, count]], most common first; hosted events only.
  def counts_by_type
    @counts_by_type ||= hosted_scope.joins(:event_type).group("event_types.name").count
                                    .sort_by { |name, count| [ -count, name ] }
  end

  # [[region, count]] via RegionLookup ("Unmapped" when it can't tell),
  # most common first; hosted events only. Grouped in SQL by the columns
  # RegionLookup reads, so it's one small query however long the period.
  def counts_by_region
    @counts_by_region ||= hosted_scope.group(:state, :county, :city).count
                                      .each_with_object(Hash.new(0)) do |((state, county, city), count), regions|
      regions[RegionLookup.for(Place.new(state:, county:, city:)) || "Unmapped"] += count
    end.sort_by { |region, count| [ -count, region ] }
  end

  # One row per host with hosted events in the period, plus every active
  # liaison (at zero) - or just the one host the log is narrowed to.
  # Busiest first.
  def host_rows
    @host_rows ||= begin
      stats = host_stats
      liaisons = account.liaisons.includes(:user).index_by(&:user_id)
      user_ids = case filter.liaison
      when "all" then stats.keys | liaisons.values.select(&:active?).map(&:user_id)
      when EventFilter::UNASSIGNED then []
      else [ host_user_id ].compact
      end
      users = account.users.where(id: user_ids - liaisons.keys).index_by(&:id)

      user_ids.filter_map do |user_id|
        liaison = liaisons[user_id]
        user = liaison&.user || users[user_id]
        next unless user

        events, weekend, meters, seconds = stats.fetch(user_id, [ 0, 0, 0, 0 ])
        HostRow.new(user_id: user_id, name: liaison&.name || user.name,
                    color: liaison&.color || Assignment::NEUTRAL_HOST_COLOR, liaison: liaison,
                    events: events, weekend: weekend, miles: (meters.to_f / METERS_PER_MILE).round,
                    drive_minutes: (seconds.to_f / 60).round)
      end.sort_by { |row| [ -row.events, row.name.to_s ] }
    end
  end

  # What the log is narrowed to, in words, for report headers.
  def filter_labels
    {
      host: host_label,
      type: event_types.find { |type| type.id.to_s == filter.type }&.name || "All event types",
      status: filter.status == "all" ? "All statuses" : EventFiltersHelper::STATUS_LABELS.fetch(filter.status, filter.status.humanize)
    }
  end

  def filtered?
    filter.filtered?
  end

  # Every type, retired ones too - an old period can still have them.
  def event_types
    @event_types ||= account.event_types.order(:name).to_a
  end

  # Current period and filters, for links that should carry them (the
  # PDF export, the form's own state).
  def to_params
    period.to_params.merge(filter.to_params(FILTER_KEYS))
  end

  def filename
    "usan-event-log-#{period.starts_on.iso8601}-to-#{period.ends_on.iso8601}.pdf"
  end

  private

  def filter_params(params)
    params = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h.with_indifferent_access
    params.slice(*FILTER_KEYS)
  end

  def scope
    filter.events.where(starts_at: period.time_range)
  end

  # The same events without the preloads, for aggregate queries.
  def aggregate_scope
    scope.unscope(:includes)
  end

  def hosted_scope
    aggregate_scope.counted_toward_load
  end

  def totals_sql
    hosted = "events.status IN (#{Event.statuses.values_at('assigned', 'completed').join(', ')})"
    status = ->(name) { "events.status = #{Event.statuses.fetch(name)}" }

    [
      "COUNT(*)",
      "COUNT(*) FILTER (WHERE #{hosted})",
      "COUNT(*) FILTER (WHERE #{status.('completed')})",
      "COUNT(*) FILTER (WHERE #{status.('unassigned')})",
      "COUNT(*) FILTER (WHERE #{status.('cancelled')})",
      "COALESCE(SUM(events.estimated_attendees) FILTER (WHERE #{hosted}), 0)",
      "COALESCE(SUM(#{DRIVE_METERS_SQL}) FILTER (WHERE #{hosted}), 0)",
      "COALESCE(SUM(#{DRIVE_SECONDS_SQL}) FILTER (WHERE #{hosted}), 0)",
      "COUNT(*) FILTER (WHERE #{hosted} AND #{WEEKEND_SQL})",
      "COUNT(*) FILTER (WHERE #{hosted} AND events.overnight_approved)"
    ].map { |sql| Arel.sql(sql) }
  end

  # { user_id => [events, weekend, meters, seconds] } over hosted events.
  def host_stats
    hosted_scope.joins(:active_assignments).group("assignments.user_id").pluck(
      Arel.sql("assignments.user_id"),
      Arel.sql("COUNT(DISTINCT events.id)"),
      Arel.sql("COUNT(DISTINCT events.id) FILTER (WHERE #{WEEKEND_SQL})"),
      Arel.sql("COALESCE(SUM(#{DRIVE_METERS_SQL}), 0)"),
      Arel.sql("COALESCE(SUM(#{DRIVE_SECONDS_SQL}), 0)")
    ).to_h { |user_id, *values| [ user_id, values ] }
  end

  # The one host the log is narrowed to, if any (inactive liaisons too -
  # EventFilter#liaisons only lists active ones).
  def host_user_id
    case filter.liaison
    when /\A\d+\z/ then account.liaisons.where(id: filter.liaison).pick(:user_id)
    when /\A#{EventFilter::OTHER_HOST_PREFIX}(\d+)\z/o then Regexp.last_match(1).to_i
    end
  end

  def host_label
    case filter.liaison
    when "all" then "All hosts"
    when EventFilter::UNASSIGNED then "Unassigned"
    else host_rows.first&.name || "All hosts"
    end
  end
end
