# Resolves a free-form address to coordinates and a ZIP via the Geocoder gem.
# A postal code is required so we can use it as the cache key.
#
# TODO:
# - Geocoder rate limits are 1 req/sec. For real traffic, a paid provider
#   (Google, Mapbox) might be necessary. Or cache geocoding results
#   indefinitely in a DB table instead of just forecasts in Rails.cache.
class GeocodingService
  Error      = Class.new(StandardError)
  NotFound   = Class.new(Error)
  MissingZip = Class.new(Error)

  Result = Struct.new(:latitude, :longitude, :postal_code, :formatted_address, keyword_init: true)

  def self.call(address)
    new(address).call
  end

  def initialize(address)
    @address = address.to_s.strip
  end

  def call
    raise NotFound, "Address is blank" if @address.empty?

    geocoder_result = Geocoder.search(@address).first
    raise NotFound, "Could not find a location for #{@address.inspect}" if geocoder_result.nil?

    postal_code = geocoder_result.postal_code.presence
    raise MissingZip, "No postal code returned for #{@address.inspect}" if postal_code.nil?

    Result.new(
      latitude: geocoder_result.latitude,
      longitude: geocoder_result.longitude,
      postal_code: postal_code,
      formatted_address: geocoder_result.address
    )
  rescue Geocoder::Error => e
    raise Error, "Geocoding failed: #{e.message}"
  end
end
