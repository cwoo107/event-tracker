# Push delivery is off until APNs/FCM credentials are in the environment
# (see config/push.yml), so specs that exercise sending tag themselves
# :push_configured to stand in for a fully configured production setup.
# Nothing is actually sent either way: ApplicationPushNotification is
# disabled in the test environment.
RSpec.configure do |config|
  config.before(:each, :push_configured) do
    allow(ApplicationPushNotification).to receive(:configured_platforms).and_return(%w[apple google])
  end
end

module PushHelpers
  # The ApplicationPushNotificationJob enqueued for `device`, with the
  # notification's attributes, e.g. { title:, body:, data: { path: } }.
  def push_job_matching(device, **attributes)
    have_enqueued_job(ApplicationPushNotificationJob)
      .with("ApplicationPushNotification", hash_including(**attributes), device)
  end
end

RSpec.configure do |config|
  config.include PushHelpers
end

RSpec::Matchers.define_negated_matcher :not_have_enqueued_job, :have_enqueued_job
