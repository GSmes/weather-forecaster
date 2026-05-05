# Caches forecast results by ZIP code.
#
# Per the assessment, forecast data is cached for 30 minutes and subsequent
# requests for the same ZIP should be served from cache. We also need to tell
# the user when a result came from the cache, so this wrapper returns both
# the forecast and a boolean indicating a cache hit.
#
# We key on a normalized ZIP (digits only, first 5 characters) so that
# "94043", "94043-1351", and "94043 " all share a single cache entry.
#
# Usage:
#   forecast, from_cache = ForecastCache.fetch("94043-1351") do
#     WeatherService.call(latitude: ..., longitude: ...)
#   end
class ForecastCache
  TTL         = 30.minutes
  KEY_PREFIX  = "forecasts".freeze

  def self.fetch(zip, &block)
    new(zip).fetch(&block)
  end

  def initialize(zip)
    @key = cache_key_for(zip)
  end

  # Returns [forecast, from_cache?]. The block is only invoked on a miss.
  def fetch
    cached = Rails.cache.read(@key)
    return [ cached, true ] if cached

    forecast = yield
    Rails.cache.write(@key, forecast, expires_in: TTL)
    [ forecast, false ]
  end

  private

  def cache_key_for(zip)
    digits = zip.to_s.gsub(/\D/, "")
    raise ArgumentError, "ZIP code is required" if digits.empty?
    "#{KEY_PREFIX}/#{digits[0, 5]}"
  end
end
