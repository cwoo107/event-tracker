RubyNative.configure do |config|
  # Ruby Native's device-registration endpoint (POST /native/push/devices)
  # saves the app's push token to the signed-in user's push_devices. It
  # calls `current_user` by default, which this app doesn't have - the
  # Rails authentication generator puts the signed-in user on Current.
  # The endpoint's controller inherits ApplicationController, so
  # require_authentication has already resumed the session (and turned a
  # signed-out request away to the sign-in page) before this runs.
  config.current_user_resolver = -> { Current.user }

  # Ruby Native's cloud screenshot capture signs in as one designated demo
  # user (see ScreenshotSignIn). Off - the endpoint answers 404 - unless
  # both env vars are set on Hatchbox.
  if ENV["RUBY_NATIVE_SCREENSHOT_KEY"].present? && ENV["RUBY_NATIVE_SCREENSHOT_EMAIL"].present?
    config.screenshot_key = ENV["RUBY_NATIVE_SCREENSHOT_KEY"]
    config.screenshot_sign_in = ->(helper) { ScreenshotSignIn.new(ENV["RUBY_NATIVE_SCREENSHOT_EMAIL"]).call(helper) }
  end
end
