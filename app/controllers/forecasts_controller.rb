# Forecast lookup orchestration.
#
# TODO:
# - As the workflow grows (forecast detail, alerts, multiple providers),
#   extract a ForecastLookup interactor returning a single Result so this
#   controller stays skinny.
# - No rate limiting on /forecast. A reverse proxy or Rack::Attack rule
#   keyed on IP would prevent abuse of upstream APIs.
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
