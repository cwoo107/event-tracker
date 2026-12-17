# A day out on the road: headquarters -> one or more chained events ->
# headquarters. Built from any event in the chain (Event#trip); walks
# Event#drive_origin_event backward and Event#continuing_event forward.
# Each event stores only its own legs (inbound, plus a return leg if it's
# the last stop), so summing the legs of #events counts every mile once.
class Trip
  # Chains are short in practice (two or three stops in a day). The cap,
  # plus the visited set, keeps a pathological or corrupt chain from
  # walking forever - previous_event validation already rules out cycles
  # for anything saved through the model.
  MAX_EVENTS = 10

  attr_reader :event

  def initialize(event)
    @event = event
  end

  # Ordered first stop to last.
  def events
    @events ||= begin
      visited = Set[event.id]
      preceding = walk(event, visited, &:drive_origin_event).reverse
      following = walk(event, visited, &:continuing_event)
      preceding + [ event ] + following
    end
  end

  def first_event
    events.first
  end

  def last_event
    events.last
  end

  def chained?
    events.size > 1
  end

  # When the liaison leaves HQ, and when they're back.
  def departure_time
    first_event.implied_departure_time
  end

  def return_time
    last_event.implied_return_time
  end

  # Every leg of the trip, HQ back to HQ. nil when no leg has been
  # calculated yet.
  def total_drive_time_minutes
    seconds = leg_values(:drive_time_seconds, :return_drive_time_seconds)
    seconds && (seconds / 60.0).round
  end

  def total_drive_distance_miles
    meters = leg_values(:drive_distance_meters, :return_drive_distance_meters)
    meters && (meters / 1609.344).round(1)
  end

  # GeoJSON FeatureCollection of every stored leg geometry for the map:
  # each event's inbound leg, then the last stop's return to HQ. Each
  # feature carries leg ("inbound"/"return") and current (true for the
  # legs of the event this trip was built from) so the map can emphasise
  # the selected event's own driving within the wider trip.
  def route_geojson
    features = events.filter_map do |stop|
      route_feature(stop.drive_route_geometry, leg: "inbound", current: stop == event)
    end
    features << route_feature(last_event.return_drive_route_geometry, leg: "return", current: last_event == event)

    { "type" => "FeatureCollection", "features" => features.compact }
  end

  private

  def walk(from, visited)
    stops = []
    current = from
    while stops.size < MAX_EVENTS - 1 && (current = yield(current)) && visited.add?(current.id)
      stops << current
    end
    stops
  end

  def leg_values(inbound, outbound)
    values = events.map { |stop| stop.public_send(inbound) } + [ last_event.public_send(outbound) ]
    return if values.all?(&:nil?)

    values.sum(&:to_i)
  end

  def route_feature(geometry, leg:, current:)
    return if geometry.blank?

    { "type" => "Feature", "geometry" => geometry, "properties" => { "leg" => leg, "current" => current } }
  end
end
