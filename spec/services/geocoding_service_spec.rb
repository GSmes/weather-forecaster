require "rails_helper"

RSpec.describe GeocodingService do
  before do
    Geocoder.configure(lookup: :test)
    Geocoder::Lookup::Test.reset
  end

  describe ".call" do
    let(:address) { "1600 Amphitheatre Pkwy, Mountain View CA" }

    context "when the address resolves with a postal code" do
      before do
        Geocoder::Lookup::Test.add_stub(
          address,
          [ {
            "latitude"    => 37.4224428,
            "longitude"   => -122.0842467,
            "address"     => "1600 Amphitheatre Pkwy, Mountain View, CA 94043, USA",
            "postal_code" => "94043"
          } ]
        )
      end

      it "returns a Result with the coordinates, ZIP, and formatted address" do
        result = described_class.call(address)

        expect(result).to have_attributes(
          latitude: 37.4224428,
          longitude: -122.0842467,
          postal_code: "94043",
          formatted_address: "1600 Amphitheatre Pkwy, Mountain View, CA 94043, USA"
        )
      end
    end

    context "when the address is blank" do
      it "raises NotFound" do
        expect { described_class.call("   ") }
          .to raise_error(GeocodingService::NotFound, /blank/)
      end
    end

    context "when no result is found" do
      before { Geocoder::Lookup::Test.add_stub(address, []) }

      it "raises NotFound" do
        expect { described_class.call(address) }
          .to raise_error(GeocodingService::NotFound, /Could not find a location/)
      end
    end

    context "when the result is missing a postal code" do
      before do
        Geocoder::Lookup::Test.add_stub(
          address,
          [ { "latitude" => 1.0, "longitude" => 2.0, "address" => "Somewhere" } ]
        )
      end

      it "raises MissingZip" do
        expect { described_class.call(address) }
          .to raise_error(GeocodingService::MissingZip)
      end
    end
  end
end
