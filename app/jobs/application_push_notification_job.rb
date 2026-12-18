# Delivers one ApplicationPushNotification to one device. Retries,
# backoff, and discarding a device whose record is gone all come from
# ActionPushNative::NotificationJob.
class ApplicationPushNotificationJob < ActionPushNative::NotificationJob
  # Surface retries through Rails.error, the same as a failed delivery -
  # a run of APNs/FCM errors usually means a credential problem.
  self.report_job_retries = true
end
