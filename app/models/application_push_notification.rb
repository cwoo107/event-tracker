# Base class for every push the app sends (through Action Push Native,
# to APNs and FCM directly). Delivery is asynchronous on the default
# Sidekiq queue via ApplicationPushNotificationJob.
#
# `enabled` keeps the gem's default (off in the test environment), so no
# spec can ever reach Apple or Google.
class ApplicationPushNotification < ActionPushNative::Notification
  # Platforms with delivery credentials in config/push.yml, as device
  # platform names ("apple", "google"). push.yml only lists a platform
  # once its environment variables are all set, so this is [] until the
  # company's Apple/Firebase accounts are connected.
  def self.configured_platforms
    ActionPushNative.config.to_h.keys.map(&:to_s)
  end
end
