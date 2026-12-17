# Google -> app for one connection: pages through events.list and hands
# each page to GoogleCalendar::IncomingItems.
#
# With a stored sync token this is an incremental sync (only what changed
# since last time). Without one - first sync, a newly chosen calendar, or
# Google expiring the token (410 GONE) - it's a full sync over
# FULL_SYNC_WINDOW, after which ExternalCalendarEvents Google no longer
# returned are pruned, since a full listing doesn't report deletions.
module GoogleCalendar
  class Pull
    FULL_SYNC_PAST = 6.months
    FULL_SYNC_FUTURE = 18.months

    def initialize(connection, client: GoogleCalendar::Client.new(connection))
      @connection = connection
      @client = client
    end

    def run!
      begin
        sync(@connection.sync_token)
      rescue SyncTokenExpired
        sync(nil)
      end
    rescue AuthorizationRevoked
      raise # the client already marked the connection
    rescue Error => e
      @connection.record_sync_error!(e.message)
      raise
    end

    private

    def sync(sync_token)
      incoming = IncomingItems.new(@connection.account)
      seen = []
      page_token = nil

      loop do
        page = @client.list_events(page_token: page_token, **window(sync_token))
        seen.concat(incoming.apply(page.items))
        page_token = page.next_page_token
        next if page_token

        prune_unseen(seen) if sync_token.nil?
        @connection.record_sync!(sync_token: page.next_sync_token)
        break
      end
    end

    def window(sync_token)
      return { sync_token: sync_token } if sync_token

      { time_min: FULL_SYNC_PAST.ago, time_max: FULL_SYNC_FUTURE.from_now }
    end

    def prune_unseen(seen)
      @connection.account.external_calendar_events.where.not(google_event_id: seen).delete_all
    end
  end
end
