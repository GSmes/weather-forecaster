# Read-through cache for forecasts, keyed on the normalized 5-digit ZIP.
# Returns [forecast, from_cache?] so the view can show a cache indicator.
class ForecastCache
  TTL        = 30.minutes
  KEY_PREFIX = "forecasts".freeze

  def self.fetch(zip, &block)
    new(zip).fetch(&block)
  end

  def initialize(zip)
    @key = cache_key_for(zip)
  end

  def fetch
    cached = Rails.cache.read(@key)
    return [ cached, true ] if cached

    forecast = yield
    Rails.cache.write(@key, forecast, expires_in: TTL)
    [ forecast, false ]
  end

  private

  # Normalize so "94043", "94043-1351", and " 94043 " share one entry.
  def cache_key_for(zip)
    digits = zip.to_s.gsub(/\D/, "")
    raise ArgumentError, "ZIP code is required" if digits.empty?
    "#{KEY_PREFIX}/#{digits[0, 5]}"
  end
end
