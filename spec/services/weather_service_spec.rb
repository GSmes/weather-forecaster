require "rails_helper"

RSpec.describe WeatherService do
  let(:latitude)  { 37.4224428 }
  let(:longitude) { -122.0842467 }

  before { ENV["OPENWEATHER_API_KEY"] = "test-key" }
  after  { ENV.delete("OPENWEATHER_API_KEY") }

  describe ".call" do
    context "with a successful response" do
      before do
        stub_request(:get, "https://api.openweathermap.org/data/2.5/weather")
          .with(query: {
            lat: latitude.to_s,
            lon: longitude.to_s,
            units: "imperial",
            appid: "test-key"
          })
          .to_return(
            status: 200,
            headers: { "Content-Type" => "application/json" },
            body: {
              "main"    => { "temp" => 68.4 },
              "weather" => [ { "description" => "clear sky" } ]
            }.to_json
          )
      end

      it "returns a Forecast with temperature and description" do
        forecast = described_class.call(latitude: latitude, longitude: longitude)

        expect(forecast).to have_attributes(
          temperature_f: 68.4,
          description: "clear sky"
        )
      end
    end

    context "when the API responds with an error status" do
      before do
        stub_request(:get, /api\.openweathermap\.org/)
          .to_return(status: 500, body: "boom")
      end

      it "raises RequestError" do
        expect { described_class.call(latitude: latitude, longitude: longitude) }
          .to raise_error(WeatherService::RequestError, /HTTP 500/)
      end
    end

    context "when the connection times out" do
      before do
        stub_request(:get, /api\.openweathermap\.org/).to_timeout
      end

      it "wraps the Faraday error as RequestError" do
        expect { described_class.call(latitude: latitude, longitude: longitude) }
          .to raise_error(WeatherService::RequestError, /failed/)
      end
    end

    context "when the API key is missing in test or production" do
      before do
        ENV.delete("OPENWEATHER_API_KEY")
        allow(Rails.application.credentials).to receive(:dig)
          .with(:openweather, :api_key).and_return(nil)
      end

      it "raises ConfigurationError" do
        expect { described_class.call(latitude: latitude, longitude: longitude) }
          .to raise_error(WeatherService::ConfigurationError)
      end
    end

    context "when the API key is missing in development" do
      before do
        ENV.delete("OPENWEATHER_API_KEY")
        allow(Rails.application.credentials).to receive(:dig)
          .with(:openweather, :api_key).and_return(nil)
        allow(Rails.env).to receive(:development?).and_return(true)
      end

      it "returns a mock forecast without making any HTTP request" do
        forecast = described_class.call(latitude: latitude, longitude: longitude)

        expect(forecast.mock).to be(true)
        expect(forecast.temperature_f).to be_a(Numeric)
        expect(forecast.description).to be_present
        expect(WebMock).not_to have_requested(:get, /openweathermap/)
      end
    end
  end
end
