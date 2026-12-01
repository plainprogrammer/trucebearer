require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe OrderLabelHelper, type: :helper do
  include RulesHelpers

  describe "province_label and order_words (spec 023 FR-3)" do
    let(:position) do
      rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ], [ :france, :fleet, :mao ], [ :france, :army, :bre ] ])
    end

    def unit_at(province) = position.units.find { |u| u.location.province.to_s == province }

    def words(order, province) = Nokogiri::HTML5.fragment(helper.order_words(order, unit_at(province))).text

    it "writes a province as its full name with the abbreviation in the mono face" do
      html = helper.province_label("lvp")
      expect(html).to eq('Liverpool (<span class="mono">LVP</span>)')
      expect(html).to be_html_safe
    end

    it "reads orders in words, full names first" do
      expect(words(rules_order(:hold, :england, :lon), "lon")).to eq("Hold")
      expect(words(move(:england, :nth, :nwg), "nth")).to eq("Move to Norwegian Sea (NWG)")
      expect(words(move(:france, :mao, :spa, :nc), "mao")).to eq("Move to Spain (SPA), north coast")
      expect(words(rules_order(:move_via_convoy, :england, :lon, to: "yor"), "lon")).to eq("Move to Yorkshire (YOR) by convoy")
      expect(words(rules_order(:support_hold, :france, :bre, target: "mao"), "bre")).to eq("Support hold in Mid-Atlantic Ocean (MAO)")
      expect(words(rules_order(:support_move, :england, :lon, from: "nth", to: "yor"), "lon")).to eq("Support North Sea (NTH) to Yorkshire (YOR)")
      expect(words(rules_order(:convoy, :england, :nth, from: "lon", to: "nwy"), "nth")).to eq("Convoy London (LON) to Norway (NWY)")
    end

    it "marks only an army's plain move to a province it cannot walk to (AC-1.9)" do
      expect(words(move(:england, :lon, :nwy), "lon")).to eq("Move to Norway (NWY), needs a convoy")
      expect(words(move(:england, :lon, :yor), "lon")).to eq("Move to Yorkshire (YOR)")
      expect(words(move(:england, :nth, :nwy), "nth")).to eq("Move to Norway (NWY)") # a fleet
    end
  end

  describe "retreats and the words of a phase's kind (spec 046 D10, D12, D15)" do
    def words(order) = Nokogiri::HTML5.fragment(helper.order_words(order, nil)).text

    it "reads a retreat with a coast in words, and a disband" do
      expect(words(rules_order(:retreat, :austria, :vie, destination: { "province" => "gal", "coast" => nil }))).to eq("Retreat to Galicia (GAL)")
      expect(words(rules_order(:retreat, :france, :mao, destination: { "province" => "spa", "coast" => "sc" }))).to eq("Retreat to Spain (SPA), south coast")
      expect(words(rules_order(:disband, :austria, :vie))).to eq("Disband")
    end

    it "words the lead, the unordered unit and the reveal's closing line by the kind of phase" do
      expect(helper.order_lead(:movement)).to eq("Tap a unit to give it an order. A unit with no order holds.")
      expect(helper.order_lead(:retreat)).to include("A unit with no order is disbanded.")
      expect([ helper.no_order_words(:movement), helper.no_order_words(:retreat) ]).to eq([ "holds", "disbands" ])
      expect(helper.unordered_closing(:movement)).to eq("Their unordered units will hold.")
      expect(helper.unordered_closing(:retreat)).to eq("Their dislodged units will be disbanded.")
    end
  end
end
