# Handles the user-facing forecast lookup flow.
#
# Two actions:
#   GET /          -> #new  : render the address-entry form
#   GET /forecast  -> #show : geocode the address, fetch weather, render result
#
# The controller deliberately stays thin: it only orchestrates the
# GeocodingService and WeatherService calls and translates their typed errors
# into a friendly flash message. Caching is layered in at the controller level
# in a follow-up commit so the cache key (ZIP code) lives close to the
# request lifecycle.
class ForecastsController < ApplicationController
  def new
  end

  def show
    address = params[:address].to_s.strip

    if address.blank?
      redirect_to root_path, alert: "Please enter an address." and return
    end

    location = GeocodingService.call(address)
    @forecast, @from_cache = ForecastCache.fetch(location.postal_code) do
      WeatherService.call(
        latitude: location.latitude,
        longitude: location.longitude
      )
    end
    @location = location
  rescue GeocodingService::Error, WeatherService::Error => e
    Rails.logger.warn("Forecast lookup failed: #{e.class}: #{e.message}")
    redirect_to root_path, alert: friendly_error_message(e)
  end

  private

  # Map internal error classes to messages safe to show end users.
  def friendly_error_message(error)
    case error
    when GeocodingService::NotFound
      "We couldn't find that address. Please try a more specific one."
    when GeocodingService::MissingZip
      "We found that location but it doesn't have a ZIP code we can use."
    when WeatherService::ConfigurationError
      "Weather lookup is not configured. Please contact the site administrator."
    else
      "Something went wrong fetching the forecast. Please try again."
    end
  end
end
