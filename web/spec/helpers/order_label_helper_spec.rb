require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe OrderLabelHelper, type: :helper do
  include RulesHelpers

  describe "province_label and order_words" do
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

    it "marks only an army's plain move to a province it cannot walk to" do
      expect(words(move(:england, :lon, :nwy), "lon")).to eq("Move to Norway (NWY), needs a convoy")
      expect(words(move(:england, :lon, :yor), "lon")).to eq("Move to Yorkshire (YOR)")
      expect(words(move(:england, :nth, :nwy), "nth")).to eq("Move to Norway (NWY)") # a fleet
    end
  end

  describe "an army's move by sea" do
    let(:position) { rules_position(units: [ [ :england, :army, :lon ] ]) }

    def words(order, unit, **options) = Nokogiri::HTML5.fragment(helper.order_words(order, unit, **options)).text

    it "says whether its convoy is ordered, and nothing of the kind for a walk or an absent unit" do
      army = position.units.first

      expect(words(move(:england, :lon, :nwy), army, convoyed: true)).to eq("Move to Norway (NWY), convoy ordered")
      expect(words(move(:england, :lon, :nwy), army, convoyed: false)).to eq("Move to Norway (NWY), needs a convoy")
      expect(words(move(:england, :lon, :yor), army, convoyed: true)).to eq("Move to Yorkshire (YOR)")
      expect(words(move(:england, :lon, :nwy), nil, convoyed: true)).to eq("Move to Norway (NWY)")
    end

    it "says by convoy for a sea move's result, except a void one" do
      army = position.units.first

      %w[succeeded bounced no_route].each do |result|
        expect(words(move(:england, :lon, :nwy), army, result: result)).to eq("Move to Norway (NWY) by convoy"), result
      end
      %w[void mystery].each do |result|
        expect(words(move(:england, :lon, :nwy), army, result: result)).to eq("Move to Norway (NWY), needs a convoy"), result
      end
    end

    it "adds nothing to a walk, a fleet or an absent unit" do
      army = position.units.first
      fleet = rules_position(units: [ [ :england, :fleet, :nth ] ]).units.first

      expect(words(move(:england, :lon, :yor), army, result: "succeeded")).to eq("Move to Yorkshire (YOR)")
      expect(words(move(:england, :nth, :nwy), fleet, result: "succeeded")).to eq("Move to Norway (NWY)")
      expect(words(move(:england, :lon, :nwy), nil, result: "succeeded")).to eq("Move to Norway (NWY)")
      expect(words(rules_order(:move_via_convoy, :england, :lon, to: "yor"), army, result: "no_route")).to eq("Move to Yorkshire (YOR) by convoy")
    end
  end

  describe "retreats and the words of a phase's kind" do
    def words(order) = Nokogiri::HTML5.fragment(helper.order_words(order, nil)).text

    it "reads a retreat with a coast in words, and a disband" do
      expect(words(rules_order(:retreat, :austria, :vie, destination: { "province" => "gal", "coast" => nil }))).to eq("Retreat to Galicia (GAL)")
      expect(words(rules_order(:retreat, :france, :mao, destination: { "province" => "spa", "coast" => "sc" }))).to eq("Retreat to Spain (SPA), south coast")
      expect(words(rules_order(:disband, :austria, :vie))).to eq("Disband")
    end

    it "words the lead, the unordered unit and the reveal's closing line by the kind of phase" do
      expect(helper.order_lead(:movement)).to eq("Tap a unit to give it an order, then submit. A unit with no order holds.")
      expect(helper.order_lead(:retreat)).to eq("Tap a unit to choose where it retreats, or to disband it, then submit. A unit with no order is disbanded.")
      expect([ helper.no_order_words(:movement), helper.no_order_words(:retreat) ]).to eq([ "holds", "disbands" ])
      expect(helper.unordered_closing(:movement)).to eq("Their unordered units will hold.")
      expect(helper.unordered_closing(:retreat)).to eq("Their dislodged units will be disbanded.")
    end
  end

  describe "builds, disbands and the adjustment phase" do
    def words(order) = Nokogiri::HTML5.fragment(helper.order_words(order, nil)).text

    it "reads a build with the type, and a fleet's coast in words, with the right article" do
      expect(words(rules_order(:build, :england, :lon, unit_type: "army", coast: nil))).to eq("Build an army")
      expect(words(rules_order(:build, :england, :lon, unit_type: "fleet", coast: nil))).to eq("Build a fleet")
      expect(words(rules_order(:build, :russia, :stp, unit_type: "fleet", coast: "sc"))).to eq("Build a fleet, south coast")
      expect(words(rules_order(:build, :russia, :stp, unit_type: "fleet", coast: "nc"))).to eq("Build a fleet, north coast")
    end

    it "words the lead, the unordered row and the reveal's closing line for builds and disbands" do
      expect(helper.order_lead(:build)).to eq("Tap a home center to choose a build, then submit.")
      expect(helper.order_lead(:disband)).to eq("Tap a unit to disband it, then submit.")
      expect([ helper.no_order_words(:build), helper.no_order_words(:disband) ]).to eq([ "no build", "keeps" ])
      expect(helper.unordered_closing(:adjustment)).to eq("Builds they haven't ordered are not made, and disbands they haven't ordered are made for them.")
    end

    it "says in the app's own words what is made of a disband not chosen, with no rule numbering" do
      expect(helper.disband_default_words).to eq("If you don't choose, your unit farthest from your supply centers goes first. At the same distance, a fleet goes before an army.")
      expect(helper.disband_default_words).not_to match(/DATC|\d/)
    end
  end

  describe "place_words" do
    def text(html) = Nokogiri::HTML5.fragment(html).text

    it "words a place with its coast" do
      { %w[bul ec] => "Bulgaria (BUL), east coast", %w[bul sc] => "Bulgaria (BUL), south coast",
        %w[spa nc] => "Spain (SPA), north coast", %w[spa sc] => "Spain (SPA), south coast",
        %w[stp nc] => "St Petersburg (STP), north coast", %w[stp sc] => "St Petersburg (STP), south coast" }.each do |(province, coast), words|
        html = helper.place_words(province, coast)

        expect(text(html)).to eq(words)
        expect(html).to be_html_safe
      end
    end

    it "words a place with no coast as province_label does" do
      expect(helper.place_words("spa")).to eq(helper.province_label("spa"))
    end
  end

  describe "a support of a fleet on a split coast" do
    def text(html) = Nokogiri::HTML5.fragment(html).text

    let(:position) do
      rules_position(units: [ [ :france, :fleet, :spa, :sc ], [ :france, :army, :bur ], [ :italy, :army, :bul ], [ :russia, :fleet, :bot ] ])
    end

    def hold_of(province) = rules_order(:support_hold, :france, :bur, target: province)
    def move_of(province) = rules_order(:support_move, :france, :bur, from: province, to: "gol")

    it "finds the coast of the fleet a support names, by its hold or its move" do
      expect([ helper.supported_coast(hold_of("spa"), position), helper.supported_coast(move_of("spa"), position) ]).to eq([ "sc", "sc" ])
    end

    it "finds no coast for a support of an army or of an empty province" do
      expect([ helper.supported_coast(move_of("bul"), position), helper.supported_coast(hold_of("mar"), position) ]).to eq([ nil, nil ])
    end

    it "never reads a coast for a convoy, or for an order that is not saved" do
      convoy = rules_order(:convoy, :france, :bot, from: "spa", to: "gol")

      expect([ helper.supported_coast(convoy, position), helper.supported_coast(nil, position) ]).to eq([ nil, nil ])
    end

    { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
      it "words a support hold of a fleet on Spain's #{word}" do
        expect(text(helper.order_words(hold_of("spa"), nil, supported_coast: coast))).to eq("Support hold in Spain (SPA), #{word}")
      end
    end

    { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
      it "words a support of a move by a fleet on Spain's #{word}" do
        words = text(helper.order_words(move_of("spa"), nil, supported_coast: coast))

        expect(words).to eq("Support Spain (SPA), #{word}, to Gulf of Lyon (GOL)")
      end
    end

    it "words a support of a move with no coast as before" do
      expect(text(helper.order_words(move_of("bul"), nil))).to eq("Support Bulgaria (BUL) to Gulf of Lyon (GOL)")
    end

    it "words a support hold with no coast as before" do
      expect(text(helper.order_words(hold_of("bul"), nil))).to eq("Support hold in Bulgaria (BUL)")
    end
  end
end
