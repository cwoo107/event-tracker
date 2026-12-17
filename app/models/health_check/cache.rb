# A write, read and delete on the cache store. The Redis store swallows
# connection errors (writes return false, reads nil), so this compares the
# value read back rather than waiting for a raise.
class HealthCheck::Cache
  def initialize(store: Rails.cache)
    @store = store
  end

  def name = "cache"

  def call
    key = "health_check:#{SecureRandom.hex(8)}"
    value = SecureRandom.hex(8)
    @store.write(key, value, expires_in: 1.minute)
    # Cleans up only after a pass: with Redis down the delete would wait out
    # another connect timeout past the probe's budget, and the key expires anyway.
    @store.read(key) == value && @store.delete(key)
  end
end
