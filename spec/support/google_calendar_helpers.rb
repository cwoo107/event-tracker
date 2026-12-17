require "google/apis/calendar_v3"

# Builds Google::Apis::CalendarV3 objects the way the API client returns
# them, so specs can feed GoogleCalendar objects realistic items without
# calling Google.
module GoogleCalendarHelpers
  def google_item(id:, summary: "Google event", status: "confirmed", starts_at: nil, ends_at: nil,
                  all_day_on: nil, usan: nil, location: nil, description: nil)
    starts_at ||= 3.days.from_now.change(hour: 9)
    ends_at ||= starts_at + 1.hour
    start, finish =
      if all_day_on
        [ Google::Apis::CalendarV3::EventDateTime.new(date: all_day_on),
         Google::Apis::CalendarV3::EventDateTime.new(date: all_day_on + 1.day) ]
      else
        [ Google::Apis::CalendarV3::EventDateTime.new(date_time: GoogleCalendar.to_google_time(starts_at)),
         Google::Apis::CalendarV3::EventDateTime.new(date_time: GoogleCalendar.to_google_time(ends_at)) ]
      end

    Google::Apis::CalendarV3::Event.new(
      id: id, summary: summary, status: status, start: start, end: finish, location: location,
      description: description, html_link: "https://calendar.google.com/event?eid=#{id}",
      extended_properties: (Google::Apis::CalendarV3::Event::ExtendedProperties.new(private: usan) if usan)
    )
  end

  def google_cancelled_item(id)
    Google::Apis::CalendarV3::Event.new(id: id, status: "cancelled")
  end

  def google_page(items, next_page_token: nil, next_sync_token: "sync-token-next")
    Google::Apis::CalendarV3::Events.new(items: items, next_page_token: next_page_token,
                                         next_sync_token: (next_sync_token unless next_page_token))
  end

  def google_client_double(connection = nil)
    instance_double(GoogleCalendar::Client, connection: connection)
  end
end

RSpec.configure do |config|
  config.include GoogleCalendarHelpers
end
