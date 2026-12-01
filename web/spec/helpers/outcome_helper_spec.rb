require "rails_helper"

# Spec 025 D6: one table of words of our own for what became of an order.
RSpec.describe OutcomeHelper, type: :helper do
  it "maps exactly the eleven documented symbols and the dislodged flag (spec 045 AC-4.1)" do
    expect(OutcomeHelper::OUTCOME_WORDS.keys).to match_array(
      %w[void held no_route bounced succeeded unmatched cut disrupted given disbanded ignored dislodged])
  end

  it "words each one (AC-1.4)" do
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

  describe "a row's heading and icon (spec 046 D12, AC-6.3)" do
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
end
