# Turn-by-turn directions to an event, for the device the link is tapped
# on. In the native app a link to another https host opens in an in-app
# browser, which can't navigate anyone anywhere, while a non-http scheme
# hands off to the app that owns it - so the app gets the platform's own
# maps scheme and the web gets Google's universal directions URL.
#
# Unlike Event#google_maps_directions_url (the reminder email, routed from
# headquarters), the origin is always left to the device: whoever taps
# this is wherever they are now, not at the office.
class DirectionsLink
  def initialize(event, platform: nil)
    @event = event
    @platform = platform
  end

  def url
    case @platform
    when "ios" then apple_maps_url
    when "android" then geo_url
    else google_maps_url
    end
  end

  private

  def coordinates
    "#{@event.latitude},#{@event.longitude}"
  end

  # Apple Maps, straight into driving directions.
  def apple_maps_url
    "maps://?#{{ daddr: coordinates, dirflg: "d" }.to_query}"
  end

  # Android's standard geo intent: opens Google Maps (or whichever maps
  # app the person chose) on a labelled pin with Directions one tap away,
  # and still works on a device without Google Maps installed.
  def geo_url
    "geo:0,0?q=#{coordinates}(#{ERB::Util.url_encode(@event.title)})"
  end

  def google_maps_url
    "https://www.google.com/maps/dir/?#{{ api: 1, destination: coordinates, travelmode: "driving" }.to_query}"
  end
end
