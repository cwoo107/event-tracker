# Active Record encryption keys (used by GoogleCalendarConnection's OAuth
# tokens). Each key comes from, in order:
#
# 1. ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY / _DETERMINISTIC_KEY /
#    _KEY_DERIVATION_SALT env vars (Hatchbox dashboard) - generate a set
#    with `bin/rails db:encryption:init`;
# 2. the active_record_encryption section of Rails credentials;
# 3. otherwise, derived from secret_key_base - so dev, test, and a
#    production that hasn't set the env vars yet all boot and work. The
#    catch: rotating SECRET_KEY_BASE without setting the env vars makes
#    stored tokens unreadable, and Google Calendar has to be reconnected.
#
# Resolved lazily (when encryption is first used), after the Rails
# railtie's own configuration, so a missing secret never breaks boot or
# assets:precompile.
ActiveSupport.on_load(:active_record_encryption) do
  {
    primary_key: "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY",
    deterministic_key: "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY",
    key_derivation_salt: "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"
  }.each do |name, env_var|
    value = ENV[env_var].presence ||
      ActiveRecord::Encryption.config.public_send("has_#{name}?") ||
      Rails.application.key_generator.generate_key("active_record_encryption/#{name}", 32).unpack1("H*")
    ActiveRecord::Encryption.config.public_send("#{name}=", value)
  end

  # Rows written before encryption was turned on stay readable.
  ActiveRecord::Encryption.config.support_unencrypted_data = true
end
