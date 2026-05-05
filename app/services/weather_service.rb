# Fetches current conditions from OpenWeatherMap's "Current Weather" endpoint.
# https://api.openweathermap.org/data/2.5/weather
class WeatherService
  Error             = Class.new(StandardError)
  ConfigurationError = Class.new(Error)
  RequestError       = Class.new(Error)

  Forecast = Struct.new(:temperature_f, :description, keyword_init: true)

  ENDPOINT = "https://api.openweathermap.org/data/2.5/weather".freeze

  def self.call(latitude:, longitude:)
    new(latitude: latitude, longitude: longitude).call
  end

  def initialize(latitude:, longitude:)
    @latitude  = latitude
    @longitude = longitude
  end

  def call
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
    key = ENV["OPENWEATHER_API_KEY"].presence ||
          Rails.application.credentials.dig(:openweather, :api_key)
    raise ConfigurationError, "OPENWEATHER_API_KEY is not set" if key.blank?
    key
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
