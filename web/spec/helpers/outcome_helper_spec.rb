require "rails_helper"

# One table of words of our own for what became of an order.
RSpec.describe OutcomeHelper, type: :helper do
  it "maps exactly the eleven documented symbols and the dislodged flag" do
    expect(OutcomeHelper::OUTCOME_WORDS.keys).to match_array(
      %w[void held no_route bounced succeeded unmatched cut disrupted given disbanded ignored dislodged])
  end

  it "words each one" do
    words = { "succeeded" => "Succeeded", "bounced" => "Bounced", "no_route" => "No route", "held" => "Held", "given" => "Given",
              "cut" => "Support cut", "unmatched" => "Not used", "disrupted" => "Convoy disrupted",
              "void" => "Not a legal order", "disbanded" => "Disbanded", "ignored" => "Not carried out", "dislodged" => "Dislodged" }

    words.each { |kind, text| expect(helper.outcome_words(kind)).to eq(text) }
  end

  it "fails loudly for a symbol the table lacks" do
    expect { helper.outcome_words("exploded") }.to raise_error(KeyError)
  end

  it "shows Dislodged first and drops a Held tag beside it" do
    row = Struct.new(:result, :dislodged)

    expect(helper.outcome_tags(row.new("held", true))).to eq(%w[dislodged])
    expect(helper.outcome_tags(row.new("bounced", true))).to eq(%w[dislodged bounced])
    expect(helper.outcome_tags(row.new("disrupted", true))).to eq(%w[dislodged disrupted])
    expect(helper.outcome_tags(row.new("succeeded", false))).to eq(%w[succeeded])
  end

  # What a row says under its order. A row the player gave nothing for is not submitted.
  def note_of(type, submitted: false, result: "held", dislodged: false, voided: false, stranded: false)
    row = PhaseResults::Row.new(order: { "type" => type }, power: "austria", province: "vie", unit: nil, result: result,
                                submitted: submitted, dislodged: dislodged, voided: voided)
    helper.result_note(row, stranded: stranded)
  end

  describe "why a unit was removed" do
    it "says it had nowhere to retreat, or that no order was given for it" do
      expect(note_of("disband", result: "disbanded", stranded: true)).to eq("Removed (nowhere to retreat)")
      expect(note_of("disband", result: "disbanded")).to eq("Removed (no order given)")
    end

    it "keeps the bounced note and adds none to a disband the player chose" do
      expect(note_of("retreat", submitted: true, result: "bounced")).to eq("Bounced, so it was disbanded")
      expect(note_of("disband", submitted: true, result: "disbanded")).to be_nil
    end
  end

  describe "holding by default" do
    it "reads as holding when no order was given, and says so of a dislodged unit without 'held'" do
      expect(note_of("hold")).to eq("No order, so it held")
      expect(note_of("hold", dislodged: true)).to eq("No order given")
    end

    it "reads as void when the power's own order was void" do
      expect(note_of("hold", voided: true)).to eq("Not a legal order, so it held")
      expect(note_of("hold", voided: true, dislodged: true)).to eq("Not a legal order")
    end

    it "says nothing under an order that was handed in" do
      expect(note_of("hold", submitted: true)).to be_nil
      expect(note_of("move", submitted: true, result: "void")).to be_nil
    end

    it "says a void retreat order was not legal, unless the unit had nowhere to go anyway" do
      expect(note_of("disband", result: "disbanded", voided: true)).to eq("Removed (not a legal order)")
      expect(note_of("disband", result: "disbanded", voided: true, stranded: true)).to eq("Removed (nowhere to retreat)")
    end
  end

  describe "a row's heading and icon" do
    let(:row) { Struct.new(:order, :unit) }
    let(:army) { PhaseResults::UnitRef.new(type: :army) }

    it "heads a build 'Build in', with the icon of the type ordered and no unit" do
      build = row.new({ "type" => "build", "unit_type" => "fleet", "coast" => "sc" }, nil)

      expect(helper.result_heading(build)).to eq("Build in ")
      expect(helper.result_icon_type(build)).to eq("fleet")
    end

    it "heads any other row by its unit, or 'Order for' when no unit of the power stood there, with no icon then" do
      expect(helper.result_heading(row.new({ "type" => "disband" }, army))).to eq("Army in ")
      expect(helper.result_icon_type(row.new({ "type" => "disband" }, army))).to eq(:army)
      expect(helper.result_heading(row.new({ "type" => "move" }, nil))).to eq("Order for ")
      expect(helper.result_icon_type(row.new({ "type" => "move" }, nil))).to be_nil
    end
  end

  describe "the province in a row's heading" do
    def place(type, coast)
      row = PhaseResults::Row.new(order: { "type" => type }, power: "russia", province: "stp", unit: PhaseResults::UnitRef.new(type: :fleet, coast: coast),
                                  result: "held", submitted: true, dislodged: false)
      Nokogiri::HTML5.fragment(helper.result_place(row)).text
    end

    it "names the coast the row's fleet stood on" do
      expect([ place("hold", "nc"), place("move", "sc") ]).to eq([ "St Petersburg (STP), north coast", "St Petersburg (STP), south coast" ])
    end

    it "names no coast for a build, whose heading is the province built in and not a unit" do
      expect(place("build", "sc")).to eq("St Petersburg (STP)")
    end
  end
end
