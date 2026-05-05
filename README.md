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

The full CI script (RuboCop, RSpec, Brakeman, bundler-audit, importmap audit)
runs via:

```bash
bin/ci
```

## Object decomposition

The application is organized as a thin controller orchestrating three small,
single-purpose service objects. Each one has a typed error class so callers
can rescue narrowly.

```
HTTP request
    │
    ▼
ForecastsController              app/controllers/forecasts_controller.rb
    │   (orchestrates services, maps errors → flash messages)
    │
    ├──► GeocodingService        app/services/geocoding_service.rb
    │       address ──► Geocoder ──► Result(lat, lon, postal_code, formatted_address)
    │
    └──► ForecastCache.fetch(zip) do
              WeatherService     app/services/weather_service.rb
                lat,lon ──► OpenWeatherMap ──► Forecast(temperature_f, description)
            end
            │ returns [forecast, from_cache?]
            ▼
        Rails.cache (memory_store, 30-minute TTL, key = "forecasts/<5-digit-zip>")
```

| Object | Responsibility | Key error types |
| --- | --- | --- |
| `ForecastsController` | Validate input, orchestrate services, render view, translate errors to user-friendly flash messages. | — |
| `GeocodingService` | Convert a free-form address to coordinates and a ZIP. Hides the Geocoder gem from callers. | `NotFound`, `MissingZip` |
| `WeatherService` | Single-purpose HTTP client for OpenWeatherMap's current-weather endpoint. Returns an immutable `Forecast` struct. | `ConfigurationError`, `RequestError` |
| `ForecastCache` | Read-through cache keyed on the normalized 5-digit ZIP. Returns `[forecast, from_cache?]` so the view can render the indicator. | `ArgumentError` (blank ZIP) |
| `GeocodingService::Result` / `WeatherService::Forecast` | Tiny `Struct`-based value objects. Immutable, easy to assert against in specs. | — |

### Why this shape?

- **Single Responsibility / Encapsulation.** No method does more than one
  thing. The controller's `#show` is ~10 lines; each service has one public
  entry point.
- **Hexagonal-ish boundary.** Geocoder and Faraday are external concerns and
  are only referenced inside their respective service objects, so swapping
  providers (e.g. Google Geocoding, WeatherAPI) only touches one file.
- **Typed errors.** Each service defines a base `Error` class and specific
  subclasses, letting `ForecastsController#friendly_error_message` produce a
  helpful message without leaking implementation details.
- **Cache wrapper, not cache calls scattered everywhere.** `ForecastCache`
  owns key normalization and TTL in one place. To swap the in-memory store
  for Redis, change [`config/environments/production.rb`](config/environments/production.rb)
  — the rest of the app is unaffected.

## Caching

- **Backend:** `Rails.cache`, configured to `:memory_store` in every
  environment. Per-process and not durable, which is fine for a 30-minute
  TTL on small payloads.
- **Key:** `"forecasts/<zip>"`, where `<zip>` is the input postal code with
  non-digits stripped and truncated to 5 characters. So `"94043"`,
  `"94043-1351"`, and `" 94043 "` all share one entry.
- **TTL:** 30 minutes (`ForecastCache::TTL`).
- **Indicator:** the show view renders a badge whose
  `data-cache-hit` attribute is `"true"` or `"false"`.

### Scaling notes

The current `:memory_store` is per-process; with multiple Puma workers or a
multi-server deployment, each process keeps its own cache. To get a shared
cache, change `config.cache_store` to `:redis_cache_store` (or `:mem_cache_store`)
in production — no other code changes are required because all cache access
goes through `ForecastCache`.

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

## Things intentionally left out

- **Persistence / Active Record.** The assessment only requires a 30-minute
  cache. Adding Postgres + Solid Cache for one ephemeral key/value would be
  over-engineering.
- **Bonus forecast detail (high/low, extended).** Could be added by extending
  `WeatherService::Forecast` and the show view; OpenWeatherMap's
  `forecast` endpoint exposes this. Skipped here in the interest of keeping
  the diff small and focused on the core requirements.
- **Front-end JavaScript.** Stimulus and Turbo are loaded by default, but no
  custom controllers were needed; the form is a plain GET request.
