# Signs Ruby Native's cloud screenshot capture in as one designated demo
# user, so the store screenshots show real signed-in screens. Registered
# as RubyNative.screenshot_sign_in in config/initializers/ruby_native.rb
# and called by the gem's /native/screenshots/session endpoint once the
# shared screenshot key checks out.
#
# Does what SessionsController#create does after a correct password
# (Authentication#start_new_session_for): this app's auth resolves the
# signed cookie to a Session row, so a cookie alone would sign nobody in.
class ScreenshotSignIn
  def initialize(email_address)
    @email_address = email_address
  end

  # helper is the gem's SignInHelper: request, cookies and session.
  def call(helper)
    user = User.find_by!(email_address: @email_address)
    session = user.sessions.create!(account: user.account_memberships.order(:created_at).first&.account,
                                    user_agent: helper.request.user_agent, ip_address: helper.request.remote_ip)
    helper.cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
  end
end
