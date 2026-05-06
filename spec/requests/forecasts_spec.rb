require "rails_helper"

RSpec.describe "Forecasts", type: :request do
  let(:address)  { "1600 Amphitheatre Pkwy, Mountain View CA" }
  let(:location) do
    GeocodingService::Result.new(
      latitude: 37.42,
      longitude: -122.08,
      postal_code: "94043",
      formatted_address: "1600 Amphitheatre Pkwy, Mountain View, CA 94043, USA"
    )
  end
  let(:forecast) { WeatherService::Forecast.new(temperature_f: 68.4, description: "clear sky") }

  describe "GET /" do
    it "renders the address form" do
      get root_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Weather Forecaster")
      expect(response.body).to include("Address")
    end
  end

  describe "GET /forecast" do
    context "with a resolvable address" do
      before do
        allow(GeocodingService).to receive(:call).with(address).and_return(location)
        allow(WeatherService).to receive(:call)
          .with(latitude: location.latitude, longitude: location.longitude)
          .and_return(forecast)
      end

      it "renders the forecast for the address" do
        get forecast_path, params: { address: address }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("68")
        expect(response.body).to include("Clear sky")
        expect(response.body).to include(location.formatted_address)
      end

      it "marks the first lookup as fresh and subsequent lookups as cached" do
        get forecast_path, params: { address: address }
        expect(response.body).to include("Fresh from the weather service")
        expect(response.body).not_to include("Served from cache")

        get forecast_path, params: { address: address }
        expect(response.body).to include("Served from cache")
        expect(response.body).not_to include("Fresh from the weather service")
      end

      it "only calls the weather service once across two requests for the same ZIP" do
        get forecast_path, params: { address: address }
        get forecast_path, params: { address: address }

        expect(WeatherService).to have_received(:call).once
      end
    end

    context "with two different addresses that resolve to the same ZIP" do
      let(:other_address) { "345 Spear St, San Francisco, CA" }
      let(:other_location) do
        GeocodingService::Result.new(
          latitude: 37.4225,
          longitude: -122.0843,
          postal_code: "94043", # same ZIP as `location`
          formatted_address: "Same ZIP, different street"
        )
      end

      before do
        allow(GeocodingService).to receive(:call).with(address).and_return(location)
        allow(GeocodingService).to receive(:call).with(other_address).and_return(other_location)
        allow(WeatherService).to receive(:call).and_return(forecast)
      end

      it "serves the second address from cache because the ZIP matches" do
        get forecast_path, params: { address: address }
        expect(response.body).to include("Fresh from the weather service")

        get forecast_path, params: { address: other_address }
        expect(response.body).to include("Served from cache")
        expect(WeatherService).to have_received(:call).once
      end
    end

    context "when the cache entry has expired" do
      before do
        allow(GeocodingService).to receive(:call).with(address).and_return(location)
        allow(WeatherService).to receive(:call).and_return(forecast)
      end

      it "fetches a fresh forecast after 30 minutes" do
        get forecast_path, params: { address: address }
        expect(response.body).to include("Fresh from the weather service")

        travel_to(Time.current + 30.minutes + 1.second) do
          get forecast_path, params: { address: address }
          expect(response.body).to include("Fresh from the weather service")
        end

        expect(WeatherService).to have_received(:call).twice
      end
    end

    context "when the address is blank" do
      it "redirects back with an alert" do
        get forecast_path, params: { address: "  " }

        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include("Please enter an address")
      end
    end

    context "when geocoding fails to find the address" do
      before do
        allow(GeocodingService).to receive(:call)
          .and_raise(GeocodingService::NotFound, "nope")
      end

      it "redirects back with a friendly alert" do
        get forecast_path, params: { address: "nowhere" }

        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include("couldn&#39;t find that address")
      end
    end

    context "when the weather provider fails" do
      before do
        allow(GeocodingService).to receive(:call).and_return(location)
        allow(WeatherService).to receive(:call)
          .and_raise(WeatherService::RequestError, "boom")
      end

      it "redirects back with a generic alert" do
        get forecast_path, params: { address: address }

        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include("Something went wrong")
      end
    end
  end
end
