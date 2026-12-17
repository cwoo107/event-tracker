require "google/apis/calendar_v3"

# The one place that calls the Google Calendar API for a connection - every
# other GoogleCalendar object goes through here, and specs stub it.
#
# Keeps the connection's access token fresh (refreshing and persisting it
# shortly before expiry, or once after a 401) and translates
# google-apis-core errors into GoogleCalendar's:
# AuthorizationRevoked (connection is marked as needing a reconnect first),
# TransientError (retry), SyncTokenExpired, NotFound.
module GoogleCalendar
  class Client
    CalendarOption = Data.define(:id, :name, :primary) do
      alias_method :primary?, :primary
    end

    WRITABLE_ROLES = %w[owner writer].freeze
    REFRESH_LEEWAY = 2.minutes
    PAGE_SIZE = 250
    RATE_LIMIT_REASONS = %w[rateLimitExceeded userRateLimitExceeded quotaExceeded].freeze

    attr_reader :connection

    def initialize(connection, service: Google::Apis::CalendarV3::CalendarService.new,
                   authorization: GoogleCalendar::Authorization.new)
      @connection = connection
      @service = service
      @authorization = authorization
    end

    # Calendars the connected Google user can add events to, primary first.
    def calendars
      entries = []
      page_token = nil
      loop do
        page = call { @service.list_calendar_lists(min_access_role: "writer", page_token: page_token) }
        entries.concat(Array(page.items))
        page_token = page.next_page_token
        break unless page_token
      end

      entries.select { |entry| WRITABLE_ROLES.include?(entry.access_role) }
             .map { |entry| CalendarOption.new(id: entry.id, name: entry.summary_override.presence || entry.summary, primary: !!entry.primary) }
             .sort_by { |option| [ option.primary? ? 0 : 1, option.name.to_s.downcase ] }
    end

    # One page of events. Pass sync_token for an incremental sync, or
    # time_min/time_max for a full one (Google rejects both together).
    # single_events expands recurring series into instances, so each
    # occurrence gets its own id - it has to be the same on every request
    # sharing a sync token, so it's fixed here.
    def list_events(sync_token: nil, page_token: nil, time_min: nil, time_max: nil)
      call do
        @service.list_events(
          calendar_id, sync_token: sync_token, page_token: page_token,
                       time_min: time_min&.iso8601, time_max: time_max&.iso8601,
                       single_events: true, show_deleted: sync_token.present?, max_results: PAGE_SIZE
        )
      end
    end

    def insert_event(google_event)
      call { @service.insert_event(calendar_id, google_event) }
    end

    def update_event(google_event_id, google_event)
      call { @service.update_event(calendar_id, google_event_id, google_event) }
    end

    # Already gone (404/410) counts as done.
    def delete_event(google_event_id)
      call { @service.delete_event(calendar_id, google_event_id) }
      true
    rescue NotFound
      true
    end

    private

    def calendar_id
      connection.calendar_id.presence || "primary"
    end

    def call
      ensure_fresh_access_token
      attempts = 0
      begin
        attempts += 1
        @service.authorization = connection.access_token
        yield
      rescue Google::Apis::AuthorizationError
        raise revoked!("Google rejected the access token") if attempts > 1

        refresh_access_token!
        retry
      end
    rescue Google::Apis::RateLimitError, Google::Apis::ServerError, Google::Apis::TransmissionError => e
      raise TransientError, e.message
    rescue Google::Apis::ClientError => e
      raise translate_client_error(e)
    end

    def translate_client_error(error)
      case error.status_code
      when 404 then NotFound.new(error.message)
      when 410
        # Same status for "syncToken expired" and "event already deleted" -
        # only events.list with a sync token means the former.
        error.body.to_s.include?("fullSyncRequired") ? SyncTokenExpired.new(error.message) : NotFound.new(error.message)
      when 403, 429
        rate_limited?(error) ? TransientError.new(error.message) : Error.new(error.message)
      else Error.new(error.message)
      end
    end

    def rate_limited?(error)
      error.status_code == 429 || RATE_LIMIT_REASONS.any? { |reason| error.body.to_s.include?(reason) }
    end

    def ensure_fresh_access_token
      expires_at = connection.access_token_expires_at
      return if connection.access_token.present? && expires_at && expires_at > REFRESH_LEEWAY.from_now

      refresh_access_token!
    end

    def refresh_access_token!
      tokens = @authorization.refresh(connection.refresh_token)
      connection.update!(access_token: tokens.access_token, refresh_token: tokens.refresh_token,
                         access_token_expires_at: tokens.expires_at)
    rescue AuthorizationRevoked => e
      raise revoked!(e.message)
    end

    def revoked!(message)
      connection.mark_needs_reconnect!
      AuthorizationRevoked.new(message)
    end
  end
end
