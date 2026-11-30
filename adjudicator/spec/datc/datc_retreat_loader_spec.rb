# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../support/datc_retreat"

# The loader of the retreat fixtures (AC-6.4 of spec 036). The fixtures themselves are run in
# datc_retreat_spec.rb.
RSpec.describe DatcRetreat do
  let(:good) do
    { "case" => "6.X.1", "summary" => "a test case",
      "position" => { "units" => [{ "power" => "italy", "type" => "army", "at" => "vie" },
                                  { "power" => "germany", "type" => "army", "at" => "boh" },
                                  { "power" => "germany", "type" => "army", "at" => "tyr" }] },
      "orders" => [{ "order" => { "type" => "support_move", "power" => "germany", "at" => "tyr", "from" => "boh", "to" => "vie" } },
                   { "order" => { "type" => "move", "power" => "germany", "at" => "boh", "destination" => "vie" } }],
      "dislodged" => [{ "power" => "italy", "type" => "army", "at" => "vie", "from" => "boh", "options" => %w[bud gal tri] }],
      "standoffs" => [],
      "retreats" => [{ "order" => { "type" => "retreat", "power" => "italy", "at" => "vie", "destination" => "gal" },
                       "check" => { "legal" => true }, "result" => "succeeded" }],
      "after" => { "units" => [{ "power" => "germany", "type" => "army", "at" => "vie" },
                               { "power" => "germany", "type" => "army", "at" => "tyr" },
                               { "power" => "italy", "type" => "army", "at" => "gal" }] } }
  end

  def parse(data, name = "6.X.1") = described_class.parse(data, name)

  def refuses(data, pattern, name = "6.X.1")
    expect { parse(data, name) }.to raise_error(Datc::FormatError, /#{name}.*#{pattern}/)
  end

  it "builds the position, the orders, the dislodged units and the retreats of a case" do
    kase = parse(good)
    expect(kase.id).to eq("6.X.1")
    expect(kase.position.phase).to eq(:movement)
    expect(kase.orders.size).to eq(2)
    expect(kase.dislodged.map { |item| item.entry.attacker_from }).to eq([:boh])
    expect(kase.dislodged.first.options).to eq([L.new(province: :bud), L.new(province: :gal), L.new(province: :tri)])
    expect(kase.retreats.first.order).to eq(O::Retreat.new(power: :italy, at: :vie, destination: L.new(province: :gal)))
    expect(kase.retreats.first.expected).to eq(TA::CheckResult.new(legal: true, reasons: []))
    expect(kase.retreats.first.result).to eq(:succeeded)
    expect(kase.after.size).to eq(3)
    expect(kase.standoffs).to eq([])
  end

  it "works out the outcomes and the position after from the fixture alone" do
    kase = parse(good)
    expect(DatcRetreat.expected_outcomes(kase)).to eq(
      [TA::Outcome.new(order: kase.retreats.first.order, result: :succeeded, submitted: true, dislodged: false)]
    )
    expect(DatcRetreat.expected_position(kase).units.size).to eq(3)
    expect(DatcRetreat.expected_position(kase).phase).to eq(:retreat)
    lone = parse(good.merge("retreats" => []))
    expect(DatcRetreat.expected_outcomes(lone)).to eq(
      [TA::Outcome.new(order: O::Disband.new(power: :italy, at: :vie), result: :disbanded, submitted: false, dislodged: false)]
    )
  end

  it "refuses what is malformed, naming the case" do
    refuses(good.merge("extra" => 1), "extra")
    refuses(good.reject { |key, _| key == "dislodged" }, "dislodged")
    refuses(good, "doesn't match", "6.X.2")
    refuses(good.merge("retreats" => [good["retreats"][0].merge("result" => "moved")]), "unknown result")
    refuses(good.merge("retreats" => [good["retreats"][0].merge("check" => { "legal" => false, "reason" => "bad" })]), "unknown reason")
    refuses(good.merge("after" => "nothing"), "after")
    refuses(good.merge("after" => { "units" => [], "extra" => 1 }), "extra")
    refuses(good.merge("orders" => ["hold"]), "order entry")
    refuses(good.merge("dislodged" => ["vie"]), "dislodged unit")
    refuses(good.merge("retreats" => ["gal"]), "retreat entry")
    refuses(good.merge("dislodged" => [good["dislodged"][0].merge("by_convoy" => "yes")]), "by_convoy")
  end

  it "reads exactly the 18 fixture files (AC-6.1)" do
    expect(DatcRetreat.files.map { |path| File.basename(path, ".yml") }).to eq(DatcRetreat::IDS)
    expect(DatcRetreat::IDS.size).to eq(18)
  end
end
