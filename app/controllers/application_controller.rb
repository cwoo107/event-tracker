class ApplicationController < ActionController::Base
  include Authentication

  # The native app's web view is whatever the phone ships (an iPhone on
  # iOS 16 is Safari 16), not a browser the person can update - blocking
  # it would 406 every screen of the app on those phones.
  allow_browser versions: :modern, unless: -> { native_app? }
end
