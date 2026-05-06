# Weather Forecaster

A small Ruby on Rails app that takes a street address, geocodes it, and shows
the current temperature for that location. Forecasts are cached for 30 minutes
per ZIP code, and the UI tells you whether a result was served from cache.

Built as a coding assessment; see [Coding-Assessment-Outline.md](Coding-Assessment-Outline.md)
for the original requirements.

## Stack

- Ruby **4.0.3** (pinned in [`.ruby-version`](.ruby-version) and [`Gemfile`](Gemfile))
- Rails **8.1**
- [Geocoder](https://github.com/alexreisner/geocoder) for address → lat/lon/ZIP (Nominatim/OSM, no API key)
- [Faraday](https://github.com/lostisland/faraday) for the OpenWeatherMap HTTP call
- `Rails.cache` with `:memory_store` for the 30-minute ZIP cache
- RSpec + WebMock for tests

The app is intentionally **stateless**: there is no database, no Active Record,
no Action Cable, and no background jobs. The only persistent state is the
in-process forecast cache.

## Setup

```bash
# 1. Install Ruby 4.0.3 (e.g. via rbenv)
rbenv install 4.0.3

# 2. Install gems
bin/setup
```

### Configuring the OpenWeatherMap API key

The app needs an OpenWeatherMap API key (free tier is fine). It is read at
runtime by [`WeatherService`](app/services/weather_service.rb) from either
of these sources, in order:

1. `ENV["OPENWEATHER_API_KEY"]` &mdash; useful for CI or one-off shells
2. `Rails.application.credentials.dig(:openweather, :api_key)` &mdash; the
   default for local development and production deployments

For this assessment, a development key is already stored in
[`config/credentials.yml.enc`](config/credentials.yml.enc) (encrypted, safe to
commit). To decrypt it locally you need the matching `config/master.key`,
which is **not** committed (see [`.gitignore`](.gitignore)) and must be
shared out-of-band (e.g., copied from another team member, a password
manager, or your secret store).

If you don't have a key, the app still works in **development**: when no key
is configured, [`WeatherService`](app/services/weather_service.rb) returns
canned data and the UI shows a "Demo mode" banner. Test and production
environments still raise `ConfigurationError` so missing keys can't sneak
into a real deployment.

To rotate or replace the key:

```bash
EDITOR="code --wait" bin/rails credentials:edit
# add or update:
# openweather:
#   api_key: your-new-key
```

In production with Kamal, expose either `RAILS_MASTER_KEY` (so the encrypted
credentials decrypt automatically) or `OPENWEATHER_API_KEY` directly &mdash;
both are declared as secrets in [`config/deploy.yml`](config/deploy.yml).

## Running the app

```bash
bin/dev          # starts the server on http://localhost:3000
```

Enter an address, click **Get forecast**, and you'll see the current
temperature plus a badge indicating whether the result was fresh or served
from cache.

## Running the tests

```bash
bundle exec rspec
```

## Object decomposition

The application is organized as a thin controller orchestrating three small, single-purpose service objects. Each one has a typed error class so callers can rescue narrowly.

| Object | Responsibility | Key error types |
| --- | --- | --- |
| `ForecastsController` | Validate input, orchestrate services, render view, translate errors to user-friendly flash messages. | — |
| `GeocodingService` | Convert a free-form address to coordinates and a ZIP. Hides the Geocoder gem from callers. | `NotFound`, `MissingZip` |
| `WeatherService` | Single-purpose HTTP client for OpenWeatherMap's current-weather endpoint. Returns an immutable `Forecast` struct. | `ConfigurationError`, `RequestError` |
| `ForecastCache` | Read-through cache keyed on the normalized 5-digit ZIP. Returns `[forecast, from_cache?]` so the view can render the indicator. | `ArgumentError` (blank ZIP) |
| `GeocodingService::Result` / `WeatherService::Forecast` | Tiny `Struct`-based value objects. Immutable, easy to assert against in specs. | — |

## Caching

- Backend: `Rails.cache` with `:memory_store`.
- Key: `"forecasts/<zip>"`, where `<zip>` is the postal code with non-digits
  stripped and truncated to 5 characters.
- TTL: 30 minutes (`ForecastCache::TTL`).
- Indicator: the show view renders a badge whose `data-cache-hit` attribute
  is `"true"` or `"false"`.

## Project layout

```
app/
  controllers/
    forecasts_controller.rb     # the only application controller
  services/
    geocoding_service.rb        # address → coords + ZIP
    weather_service.rb          # coords → current weather
    forecast_cache.rb           # ZIP-keyed read-through cache
  views/
    forecasts/
      new.html.erb              # address form
      show.html.erb             # forecast result + cache indicator
config/
  initializers/
    geocoder.rb                 # Nominatim/OSM lookup config
  routes.rb                     # root + GET /forecast
spec/
  services/                     # unit specs for the three services
  requests/                     # request specs for the controller
```

## Known limitations & improvement ideas

These are intentional tradeoffs given the scope; corresponding `# TODO:`
comments live at the top of the relevant file.

### Functionality
- **Bonus forecast detail (high/low, 5-day extended)** &mdash; extend
  `WeatherService::Forecast` and add a call to OpenWeatherMap's
  `/data/2.5/forecast` endpoint. (See [`weather_service.rb`](app/services/weather_service.rb).)
- **No rate limiting on `/forecast`** &mdash; a reverse proxy or `Rack::Attack`
  rule keyed on IP would prevent abuse of upstream APIs. (See
  [`forecasts_controller.rb`](app/controllers/forecasts_controller.rb).)

### Scaling & resilience
- **Per-process cache.** `:memory_store` is local to each Puma worker. For a
  shared cache, swap the store for `:redis_cache_store` in production. (See
  [`forecast_cache.rb`](app/services/forecast_cache.rb).)
- **Cold-cache thundering herd.** N concurrent requests for the same ZIP all
  hit OpenWeatherMap. Mitigate with `Rails.cache.fetch(... race_condition_ttl:)`.
  (See [`forecast_cache.rb`](app/services/forecast_cache.rb).)
- **No retries / circuit breaker.** A failed upstream request bubbles up to
  the user. `Faraday::Retry` with backoff and/or a circuit breaker would
  harden this. (See [`weather_service.rb`](app/services/weather_service.rb).)
- **Geocoder rate limits.** Nominatim allows 1 req/sec. For real traffic, use
  a paid provider (Google, Mapbox), or cache geocoding results indefinitely
  in a DB table instead of just forecasts in `Rails.cache`. (See
  [`geocoding_service.rb`](app/services/geocoding_service.rb).)

### Maintainability
- **Inline orchestration in the controller.** As the workflow grows (forecast
  detail, alerts, multiple providers), extract a `ForecastLookup` interactor
  returning a single Result so the controller stays trivial. (See
  [`forecasts_controller.rb`](app/controllers/forecasts_controller.rb).)

### Observability
- Errors are only logged at the controller; there are no metrics. Instrument
  request count, latency, and cache hit ratio in `WeatherService` and
  `ForecastCache` (e.g. via StatsD or OpenTelemetry). (See
  [`weather_service.rb`](app/services/weather_service.rb).)
