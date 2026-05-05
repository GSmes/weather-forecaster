require "rails_helper"

RSpec.describe ForecastCache do
  let(:forecast) { WeatherService::Forecast.new(temperature_f: 70.0, description: "sunny") }

  describe ".fetch" do
    it "calls the block on a cache miss and reports from_cache=false" do
      called = 0
      result, from_cache = described_class.fetch("94043") do
        called += 1
        forecast
      end

      expect(called).to eq(1)
      expect(result).to eq(forecast)
      expect(from_cache).to be(false)
    end

    it "returns the cached forecast without calling the block on a hit" do
      described_class.fetch("94043") { forecast }

      called = 0
      result, from_cache = described_class.fetch("94043") do
        called += 1
        WeatherService::Forecast.new(temperature_f: 0.0, description: "should not run")
      end

      expect(called).to eq(0)
      expect(result).to eq(forecast)
      expect(from_cache).to be(true)
    end

    it "shares an entry across ZIP+4 and 5-digit forms" do
      described_class.fetch("94043-1351") { forecast }

      _, from_cache = described_class.fetch("94043") { raise "should not be called" }
      expect(from_cache).to be(true)
    end

    it "uses separate entries for different ZIPs" do
      described_class.fetch("94043") { forecast }

      called = 0
      _, from_cache = described_class.fetch("10001") do
        called += 1
        WeatherService::Forecast.new(temperature_f: 32.0, description: "snow")
      end

      expect(called).to eq(1)
      expect(from_cache).to be(false)
    end

    it "expires entries after the configured TTL" do
      described_class.fetch("94043") { forecast }

      travel_to(Time.current + ForecastCache::TTL + 1.second) do
        called = 0
        _, from_cache = described_class.fetch("94043") do
          called += 1
          forecast
        end

        expect(called).to eq(1)
        expect(from_cache).to be(false)
      end
    end

    it "raises when the ZIP is blank" do
      expect { described_class.fetch("") { forecast } }
        .to raise_error(ArgumentError)
    end
  end
end
