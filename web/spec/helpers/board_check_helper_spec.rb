require "rails_helper"
require_relative "../support/rules_helpers"

# The words of the seat page's board check, which the order list and the picker use for a unit too.
RSpec.describe BoardCheckHelper, type: :helper do
  include RulesHelpers

  def words(province, type, coast = nil)
    unit = rules_position(units: [ [ :france, type, province, coast ] ]).units.first
    Nokogiri::HTML5.fragment(helper.board_unit_words(unit)).text
  end

  it "words a fleet on each of the six coasts, and an army with none" do
    { %i[bul ec] => "Bulgaria (BUL), east coast", %i[bul sc] => "Bulgaria (BUL), south coast",
      %i[spa nc] => "Spain (SPA), north coast", %i[spa sc] => "Spain (SPA), south coast",
      %i[stp nc] => "St Petersburg (STP), north coast", %i[stp sc] => "St Petersburg (STP), south coast" }.each do |(province, coast), place|
      expect(words(province, :fleet, coast)).to eq("Fleet in #{place}")
    end

    { bul: "Bulgaria (BUL)", spa: "Spain (SPA)", stp: "St Petersburg (STP)" }.each do |province, place|
      expect(words(province, :army)).to eq("Army in #{place}")
    end
  end

  it "words a unit's place with the shared place words, so the coast is written once" do
    allow(helper).to receive(:place_words).and_call_original

    words("spa", :fleet, :sc)

    expect(helper).to have_received(:place_words).with(:spa, :sc)
  end

  it "counts each noun on its own" do
    expect(helper.board_counts(1, 1)).to eq("1 unit and 1 supply center.")
    expect(helper.board_counts(0, 3)).to eq("0 units and 3 supply centers.")
  end

  it "lists supply centers by full name with the abbreviation, in the order given" do
    expect(helper.board_centers_words(%w[bre mar]).to_str.gsub(/<[^>]+>/, "")).to eq("Brest (BRE), Marseilles (MAR)")
  end
end
