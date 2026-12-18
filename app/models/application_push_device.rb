# A phone or tablet registered for push by the native app (Ruby Native's
# POST /native/push/devices, which saves it to the signed-in User's
# push_devices). A token Apple or Google reports as dead is destroyed by
# ActionPushNative::Device's TokenError handling.
class ApplicationPushDevice < ActionPushNative::Device
  # Devices on a platform we hold credentials for - the only ones worth
  # enqueuing a delivery job for. See ApplicationPushNotification.configured_platforms.
  scope :deliverable, -> { where(platform: ApplicationPushNotification.configured_platforms) }

  # A token identifies one app install, not a person. When someone else
  # signs in on the same phone, the app registers its token under them, so
  # the previous owner's row for that token goes - otherwise their
  # notifications would keep arriving on a phone they've handed over.
  before_save :release_token_from_previous_owner, if: :will_save_change_to_token?

  # Also guards jobs enqueued before a platform's credentials were removed:
  # without this, the gem raises "platform is not configured" and Sidekiq
  # retries a job that can never succeed.
  def push(notification)
    super if platform.in?(ApplicationPushNotification.configured_platforms)
  end

  private

  def release_token_from_previous_owner
    self.class.where(token: token).where.not(id: id).delete_all
  end
end
