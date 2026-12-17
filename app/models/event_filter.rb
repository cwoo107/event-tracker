# The events screen's filters - search, event type, host (liaison),
# status, and timeframe - turned into one account-scoped relation, so the
# map sidebar/markers and the events table always agree on what "these
# filters" means. Takes raw request params (or a plain hash) and
# normalizes anything unrecognized back to its default rather than
# raising, since these all come straight from a URL.
#
#   filter = EventFilter.new(account: Current.account, params: params)
#   filter.events            # every matching event, hosts/type preloaded
#   filter.paginated_events  # one sorted page of them, for the table
#
# The map only honors SHARED_KEYS (it groups by status itself and always
# shows every date); the table honors all of them.
class EventFilter
  SHARED_KEYS = %i[q type liaison].freeze
  TABLE_KEYS = %i[status when dir].freeze

  STATUSES = %w[unassigned assigned completed cancelled].freeze
  TIMEFRAMES = %w[upcoming past all].freeze
  DIRECTIONS = %w[asc desc].freeze
  UNASSIGNED = "unassigned".freeze
  OTHER_HOST_PREFIX = "user-".freeze
  PER_PAGE = 50
  # Far past any real account, but keeps (page - 1) * PER_PAGE well inside
  # a bigint OFFSET whatever number is typed into the URL.
  MAX_PAGE = 100_000

  attr_reader :account, :q, :type, :liaison, :status, :timeframe, :page

  def initialize(account:, params: {}, default_timeframe: "all")
    @account = account
    @params = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h.with_indifferent_access

    @q = scalar(:q).strip
    @type = scalar(:type).match?(/\A\d+\z/) ? scalar(:type) : "all"
    @liaison = normalize_liaison(scalar(:liaison))
    @status = STATUSES.include?(scalar(:status)) ? scalar(:status) : "all"
    @timeframe = TIMEFRAMES.include?(scalar(:when)) ? scalar(:when) : default_timeframe
    @direction = scalar(:dir) if DIRECTIONS.include?(scalar(:dir))
    @page = scalar(:page).to_i.clamp(1, MAX_PAGE)
  end

  # Every matching event in the account, unordered, with what list rows,
  # table rows, and map markers read preloaded (event type, every active
  # host and their liaison color). Host filtering goes through a subquery
  # rather than a join so the preloaded hosts are still *all* of an
  # event's hosts, not just the one being filtered on.
  def events
    scope = account.events.includes(:event_type, :liaisons, active_assignments: [ :user, :liaison ])
    scope = scope.where(event_type_id: type) unless type == "all"
    scope = scope.where(status: status) unless status == "all"
    scope = filter_by_host(scope)
    scope = filter_by_timeframe(scope)
    filter_by_search(scope)
  end

  # Earliest first, except "past", which reads backward from today.
  def direction
    @direction || (timeframe == "past" ? "desc" : "asc")
  end

  def sorted_events
    events.order(starts_at: direction, id: direction)
  end

  def paginated_events
    sorted_events.limit(PER_PAGE).offset((page - 1) * PER_PAGE)
  end

  def total_count
    @total_count ||= events.count
  end

  def next_page
    page + 1 if page * PER_PAGE < total_count
  end

  def previous_page
    page - 1 if page > 1
  end

  def first_position
    total_count.zero? ? 0 : ((page - 1) * PER_PAGE) + 1
  end

  def last_position
    [ page * PER_PAGE, total_count ].min
  end

  # Options for the liaison filter: active liaisons, then account members
  # who host events without a Liaison profile (coordinators/admins
  # assigned directly) - offered only when they actually host something.
  def liaisons
    @liaisons ||= account.liaisons.active.includes(:user).sort_by(&:name)
  end

  def other_hosts
    @other_hosts ||= User.where(id: Assignment.active.where(liaison_id: nil, event_id: account.events.select(:id))
                                              .select(:user_id)).order(:name).to_a
  end

  # The non-default filter values, for links that should carry the
  # current filters (the Map | Table toggle, sort headers, pagination).
  def to_params(keys = SHARED_KEYS + TABLE_KEYS)
    {
      q: q.presence,
      type: (type unless type == "all"),
      liaison: (liaison unless liaison == "all"),
      status: (status unless status == "all"),
      when: timeframe,
      dir: @direction
    }.slice(*keys).compact
  end

  def shared_params
    to_params(SHARED_KEYS)
  end

  def filtered?
    q.present? || type != "all" || liaison != "all" || status != "all"
  end

  private

  def scalar(key)
    value = @params[key]
    value.is_a?(String) || value.is_a?(Integer) ? value.to_s : ""
  end

  def normalize_liaison(value)
    if value == UNASSIGNED || value.match?(/\A\d+\z/) || value.match?(/\A#{OTHER_HOST_PREFIX}\d+\z/o)
      value
    else
      "all"
    end
  end

  def filter_by_host(scope)
    case liaison
    when "all" then scope
    when UNASSIGNED then scope.where.not(id: Assignment.active.select(:event_id))
    when /\A#{OTHER_HOST_PREFIX}(\d+)\z/o
      scope.where(id: Assignment.active.where(user_id: Regexp.last_match(1)).select(:event_id))
    else scope.where(id: Assignment.active.where(liaison_id: liaison).select(:event_id))
    end
  end

  def filter_by_timeframe(scope)
    today = Time.current.beginning_of_day

    case timeframe
    when "upcoming" then scope.where(starts_at: today..)
    when "past" then scope.where(starts_at: ...today)
    else scope
    end
  end

  # Title, place, requester, or an exact reference code ("EV-1042").
  def filter_by_search(scope)
    return scope if q.blank?

    pattern = "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
    conditions = "events.title ILIKE :q OR events.city ILIKE :q OR events.county ILIKE :q " \
                 "OR events.requester_name ILIKE :q OR events.requester_organization ILIKE :q"
    reference_id = q[/\AEV-(\d+)\z/i, 1]&.to_i&.-(1000)
    conditions += " OR events.id = :id" if reference_id
    scope.where(conditions, q: pattern, id: reference_id)
  end
end
