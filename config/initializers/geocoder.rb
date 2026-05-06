# Geocoder configuration.
#
# We use the free Nominatim (OpenStreetMap) lookup so the application can run
# without any third-party API keys. A descriptive User-Agent is required by
# Nominatim's usage policy.
Geocoder.configure(
  lookup: :nominatim,
  use_https: true,
  timeout: 5,
  units: :fahrenheit,
  http_headers: {
    "User-Agent" => "WeatherForecaster/1.0 (https://github.com/example/weather-forecaster)"
  }
)
