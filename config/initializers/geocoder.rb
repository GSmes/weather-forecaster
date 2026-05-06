Geocoder.configure(
  lookup: :nominatim,
  use_https: true,
  timeout: 5,
  units: :fahrenheit,
  http_headers: {
    "User-Agent" => "WeatherForecaster/1.0 (https://github.com/example/weather-forecaster)"
  }
)
