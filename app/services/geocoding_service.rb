# Translates a free-form street address into the geographic data the rest of
# the application needs to fetch and cache a forecast.
#
# This is a thin wrapper around the Geocoder gem. We isolate it behind a
# service object so the controller and the WeatherService never see the
# Geocoder API directly: if we ever swap providers (Google, Mapbox, etc.) only
# this file changes.
#
# Usage:
#   result = GeocodingService.call("1600 Amphitheatre Pkwy, Mountain View CA")
#   result.latitude        # => 37.4224428
#   result.longitude       # => -122.0842467
#   result.postal_code     # => "94043"
#   result.formatted_address
#
# Raises GeocodingService::Error if the address cannot be resolved or is
# missing a postal code (we require one for the ZIP-keyed cache).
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
    # Wrap any provider-specific error so callers only need to rescue our
    # own error class.
    raise Error, "Geocoding failed: #{e.message}"
  end
end
