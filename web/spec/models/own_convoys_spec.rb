require "rails_helper"
require_relative "../support/rules_helpers"

# Which of a seat's moves its own saved orders carry by sea, with every other unit holding.
RSpec.describe OwnConvoys do
  include RulesHelpers

  let(:position) { rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]) }
  let(:army) { move(:england, :lon, :nwy) }
  let(:fleet) { rules_order(:convoy, :england, :nth, from: "lon", to: "nwy") }

  it "one fleet of the seat's own carries the move" do
    expect(described_class.provinces(position, { "lon" => army, "nth" => fleet })).to eq(Set["lon"])
  end
end
