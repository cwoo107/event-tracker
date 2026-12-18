class PagesController < ApplicationController
  allow_unauthenticated_access

  # GET / for signed-out visitors - signed-in users are sent straight to
  # the map, so this marketing page is only ever seen before sign in.
  # The native app never shows it at all (a marketing page as an app's
  # first screen is an App Store 4.2.2 rejection): there, / is sign in, or
  # Today - the first tab - once signed in.
  def home
    if native_app?
      redirect_to(authenticated? ? today_path : new_session_path)
    elsif authenticated?
      redirect_to map_path
    end
  end

  # GET /privacy - public, signed in or not: App Store Connect and Google
  # Play link to it, and the app's More screen opens it.
  def privacy
    @policy = PrivacyPolicy.new
  end
end
