require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe BoardMap do
  include RulesHelpers

  let(:position) do
    rules_position(units: [ [ "france", "army", "par" ], [ "england", "fleet", "lon" ] ], ownership: { "par" => "france", "lon" => "england" })
  end

  def drawn(position) = Nokogiri::XML(BoardMap.new(position).svg).tap(&:remove_namespaces!)

  it "draws one unit for each the position holds and one roundel for each supply center" do
    doc = drawn(position)

    expect(doc.css("g.map-unit").size).to eq(2)
    expect(doc.css("g.map-center").size).to eq(34)
  end
end
