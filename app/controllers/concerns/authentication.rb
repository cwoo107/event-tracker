module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private

  def authenticated?
    resume_session
  end

  def require_authentication
    resume_session || request_authentication
  end

  def resume_session
    Current.session ||= find_session_by_cookie
  end

  def find_session_by_cookie
    Session.find_by(id: cookies.signed[:session_id])
  end

  def request_authentication
    session[:return_to_after_authenticating] = request.url
    # main_app: this also runs inside the Ruby Native engine's controllers
    # (push device registration inherits ApplicationController), where a
    # bare new_session_path doesn't resolve.
    redirect_to main_app.new_session_path
  end

  def after_authentication_url
    session.delete(:return_to_after_authenticating) || root_url
  end

  # account: defaults to whichever of the user's accounts they joined
  # first - login doesn't know which one they mean to work in yet, so
  # this is just a starting point; they can switch from the account
  # dropdown once signed in.
  def start_new_session_for(user, account: user.account_memberships.order(:created_at).first&.account)
    user.sessions.create!(account: account, user_agent: request.user_agent, ip_address: request.remote_ip).tap do |new_session|
      Current.session = new_session
      cookies.signed.permanent[:session_id] = { value: new_session.id, httponly: true, same_site: :lax }
    end
  end

  def terminate_session
    Current.session.destroy
    cookies.delete(:session_id)
  end
end
