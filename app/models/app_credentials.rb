# Each secret can come from either an environment variable - set through
# a platform dashboard (Hatchbox, Heroku, etc.) with no server access
# needed - or Rails encrypted credentials, which are more convenient for
# local development. The environment variable wins if both are set;
# neither is required to exist for the other to work.
module AppCredentials
  def self.mapbox_access_token
    ENV["MAPBOX_ACCESS_TOKEN"].presence || Rails.application.credentials.dig(:mapbox, :access_token)
  end

  DOMAIN_PATTERN = /\A[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+\z/i

  # Sanitized so this is always safe to embed in a From/EHLO domain even
  # if the raw env var/credential has stray whitespace or was mistakenly
  # set to a full address (e.g. postmaster@mg.example.com) instead of a
  # bare domain - either broke SMTP with "cannot parse from address".
  def self.mailgun_domain
    raw = ENV["MAILGUN_SMTP_DOMAIN"].presence || Rails.application.credentials.dig(:mailgun, :domain)
    return nil unless raw

    domain = raw.to_s.strip
    domain = domain.split("@").last if domain.include?("@")

    unless domain.match?(DOMAIN_PATTERN)
      Rails.logger.warn("AppCredentials.mailgun_domain: #{raw.inspect} doesn't look like a valid domain (sanitized to #{domain.inspect}) - ignoring it")
      return nil
    end

    domain
  end

  def self.mailgun_smtp_username
    ENV["MAILGUN_SMTP_USERNAME"].presence || Rails.application.credentials.dig(:mailgun, :smtp_username)
  end

  def self.mailgun_smtp_password
    ENV["MAILGUN_SMTP_PASSWORD"].presence || Rails.application.credentials.dig(:mailgun, :smtp_password)
  end

  def self.app_host
    ENV["APP_HOST"].presence || Rails.application.credentials.dig(:app, :host)
  end

  # DigitalOcean Spaces (S3-compatible) for Active Storage - see
  # config/storage.yml and config/initializers/active_storage.rb.
  def self.do_spaces_access_key_id
    ENV["DO_SPACES_ACCESS_KEY_ID"].presence || Rails.application.credentials.dig(:do_spaces, :access_key_id)
  end

  def self.do_spaces_secret_access_key
    ENV["DO_SPACES_SECRET_ACCESS_KEY"].presence || Rails.application.credentials.dig(:do_spaces, :secret_access_key)
  end

  def self.do_spaces_region
    ENV["DO_SPACES_REGION"].presence || Rails.application.credentials.dig(:do_spaces, :region)
  end

  def self.do_spaces_bucket
    ENV["DO_SPACES_BUCKET"].presence || Rails.application.credentials.dig(:do_spaces, :bucket)
  end

  def self.do_spaces_endpoint
    ENV["DO_SPACES_ENDPOINT"].presence || Rails.application.credentials.dig(:do_spaces, :endpoint)
  end

  # Active Storage only switches to the Spaces bucket once one is named,
  # so nothing breaks before the env vars are set on Hatchbox.
  def self.do_spaces_configured?
    do_spaces_bucket.present?
  end

  def self.google_client_id
    ENV["GOOGLE_CLIENT_ID"].presence || Rails.application.credentials.dig(:google, :client_id)
  end

  def self.google_client_secret
    ENV["GOOGLE_CLIENT_SECRET"].presence || Rails.application.credentials.dig(:google, :client_secret)
  end
end
