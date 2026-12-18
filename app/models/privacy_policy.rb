# The facts the public privacy policy (/privacy) states about who runs the
# service and how to reach them - the parts that differ by deployment and
# that the operator's counsel signs off on - kept in one place so the page
# itself is only copy. Contact details come from environment variables
# (Hatchbox), and the page leaves out any that aren't set rather than
# printing a blank.
class PrivacyPolicy
  # Change whenever the policy's substance changes; the page shows it.
  LAST_UPDATED = Date.new(2026, 12, 18)

  # How the app already names its operator to visitors (the marketing
  # page header), until PRIVACY_OPERATOR_NAME gives the legal name.
  DEFAULT_OPERATOR = "USAN Marketing & Education".freeze

  def last_updated
    LAST_UPDATED
  end

  def operator
    ENV["PRIVACY_OPERATOR_NAME"].presence || DEFAULT_OPERATOR
  end

  def contact_email
    ENV["PRIVACY_CONTACT_EMAIL"].presence
  end

  def mailing_address
    ENV["PRIVACY_MAILING_ADDRESS"].presence
  end

  # Where event photos live: Active Storage switches to DigitalOcean
  # Spaces only once a bucket is configured (see
  # config/initializers/active_storage.rb), so the policy names the
  # provider only when it's actually in use.
  def photo_storage_provider
    "DigitalOcean" if AppCredentials.do_spaces_configured?
  end
end
