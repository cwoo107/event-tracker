namespace :events do
  # Recomputes both drive legs for every event via Mapbox: inbound (from HQ,
  # or from the previous event when chained) and the return to HQ (cleared
  # when a later event continues the trip). Calls Mapbox up to ~5 times per
  # event, so run it deliberately:
  #   bin/rails events:refresh_drive_times
  desc "Recompute inbound and return drive legs (time/distance/route) for every event with a location, via Mapbox"
  task refresh_drive_times: :environment do
    events = Event.where.not(location: nil).where.not(status: :cancelled)
    total = events.count
    not_found = []

    events.find_each.with_index(1) do |event, index|
      event.refresh_drive_time!
      event.reload
      status =
        if event.drive_time_minutes
          back = event.returns_to_headquarters? ? "back #{event.return_drive_time_minutes || '?'}m" : "continues to ##{event.continuing_event.id}"
          "from #{event.drive_origin_name.truncate(30)} #{event.drive_time_minutes}m / #{event.drive_distance_miles}mi, #{back}"
        else
          "not found"
        end
      not_found << event if event.drive_time_minutes.nil?
      puts "[#{index}/#{total}] ##{event.id} #{event.title.truncate(50)} - #{status}"
    end

    puts "\nDone. #{total - not_found.size}/#{total} updated."
    puts "Mapbox couldn't find a route for: #{not_found.map(&:id).join(', ')}" if not_found.any?
  end
end
