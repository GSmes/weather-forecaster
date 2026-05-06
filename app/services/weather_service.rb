# Fetches current conditions from OpenWeatherMap's "Current Weather" endpoint.
# https://api.openweathermap.org/data/2.5/weather
#
# TODO:
# - Bonus forecast detail (today's high/low, 5-day outlook) by extending Forecast
#   and adding a second HTTP call here.
# - A single failed upstream request bubbles up to the user. Faraday::Retry
#   with backoff and/or a circuit breaker would harden this.
# - Observability: Errors are only logged at the controller. Adding metrics
#   (request count, latency, cache hit ratio) and structured logs would help.
class WeatherService
  Error             = Class.new(StandardError)
  ConfigurationError = Class.new(Error)
  RequestError       = Class.new(Error)

  Forecast = Struct.new(:temperature_f, :description, :mock, keyword_init: true)

  ENDPOINT = "https://api.openweathermap.org/data/2.5/weather".freeze

  def self.call(latitude:, longitude:)
    new(latitude: latitude, longitude: longitude).call
  end

  def initialize(latitude:, longitude:)
    @latitude  = latitude
    @longitude = longitude
  end

  def call
    return mock_forecast if mock_mode?

    response = http_client.get(ENDPOINT) do |req|
      req.params["lat"]   = @latitude
      req.params["lon"]   = @longitude
      req.params["units"] = "imperial" # Fahrenheit, mph
      req.params["appid"] = api_key
    end

    raise RequestError, "OpenWeatherMap returned HTTP #{response.status}" unless response.success?

    parse(response.body)
  rescue Faraday::Error => e
    raise RequestError, "OpenWeatherMap request failed: #{e.message}"
  end

  private

  # In development, fall back to canned data when no API key is configured so
  # reviewers can run the app without provisioning credentials. Test and
  # production still raise ConfigurationError.
  def mock_mode?
    Rails.env.development? && api_key_value.blank?
  end

  def mock_forecast
    Forecast.new(temperature_f: 68.0, description: "partly cloudy", mock: true)
  end

  def parse(body)
    payload = body.is_a?(Hash) ? body : JSON.parse(body)
    main    = payload["main"] || {}
    weather = (payload["weather"] || []).first || {}

    Forecast.new(
      temperature_f: main["temp"],
      description: weather["description"]
    )
  rescue JSON::ParserError => e
    raise RequestError, "Could not parse weather response: #{e.message}"
  end

  def api_key
    key = api_key_value
    raise ConfigurationError, "OPENWEATHER_API_KEY is not set" if key.blank?
    key
  end

  def api_key_value
    ENV["OPENWEATHER_API_KEY"].presence ||
      Rails.application.credentials.dig(:openweather, :api_key)
  end

  def http_client
    @http_client ||= Faraday.new do |f|
      f.request  :url_encoded
      f.response :json, content_type: /\bjson$/
      f.options.timeout      = 5
      f.options.open_timeout = 2
    end
  end
end
