# Production and development store uploads on the DigitalOcean Spaces
# bucket (the :digitalocean service in config/storage.yml) once one is
# configured via DO_SPACES_* env vars or credentials, and fall back to
# :local until then. Test always uses :test (config/environments/test.rb).
#
# to_prepare rather than top level for the same reason as
# config/initializers/action_mailer.rb: AppCredentials is autoloaded from
# app/models. Prepare callbacks run before eager loading, i.e. before
# ActiveStorage::Blob loads and reads config.active_storage.service.
Rails.application.config.to_prepare do
  next if Rails.env.test?

  Rails.application.config.active_storage.service = AppCredentials.do_spaces_configured? ? :digitalocean : :local
end

# Active Storage's built-in routes (direct uploads, and the permanent
# blob/representation URLs) require a signed-in session like every app
# page - see ActiveStorageAuthentication. DiskController is left alone:
# its URLs are the short-lived signed ones these redirect to, and the
# browser's direct-upload PUT goes there.
Rails.application.config.to_prepare do
  [
    ActiveStorage::DirectUploadsController,
    ActiveStorage::Blobs::RedirectController,
    ActiveStorage::Blobs::ProxyController,
    ActiveStorage::Representations::RedirectController,
    ActiveStorage::Representations::ProxyController
  ].each { |controller| controller.include ActiveStorageAuthentication }
end
