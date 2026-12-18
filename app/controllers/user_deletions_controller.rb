# "Delete account" from Settings/More: a signed-in person permanently
# deletes their own login (see UserDeletion for exactly what goes and what
# stays). The path ends in /new, so in the native app it opens as a modal;
# on success the redirect to sign-in has no modal tag, which closes it.
class UserDeletionsController < ApplicationController
  # Same limit as sign in: the password check here is just as guessable.
  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to new_user_deletion_path, alert: "Try again later." }

  def new
    @user_deletion = UserDeletion.new(Current.user)
  end

  def create
    @user_deletion = UserDeletion.new(Current.user)

    if Current.user.authenticate(params[:password].to_s)
      @user_deletion.perform!
      sign_out_deleted_user
      redirect_to new_session_path, notice: "Your account has been deleted.", status: :see_other
    else
      flash.now[:alert] = "That password isn't right."
      render :new, status: :unprocessable_entity
    end
  end

  private

  # UserDeletion already destroyed every session row (or the whole
  # account the session pointed at), so only the cookies are left to
  # clear; terminate_session would try to destroy the row again.
  def sign_out_deleted_user
    Current.session = nil
    cookies.delete(:session_id)
    reset_session
  end
end
