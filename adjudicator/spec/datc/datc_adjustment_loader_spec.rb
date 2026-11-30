# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../support/datc_adjustment"

# The loader of the adjustment fixtures (AC-7.3 of spec 037). The fixtures themselves are run in
# datc_adjustment_spec.rb.
RSpec.describe DatcAdjustment do
  let(:good) do
    { "case" => "6.X.1", "summary" => "a test case",
      "position" => { "units" => [], "ownership" => { "mos" => "russia", "bud" => "russia" } },
      "counts" => { "russia" => { "builds" => 2, "disbands" => 0 } },
      "orders" => [{ "order" => { "type" => "build", "power" => "russia", "at" => "mos", "unit_type" => "army" },
                     "check" => { "legal" => true }, "result" => "succeeded" },
                   { "order" => { "type" => "build", "power" => "russia", "at" => "mos", "unit_type" => "army" },
                     "check" => { "legal" => true }, "result" => "ignored" }],
      "implied" => [{ "power" => "france", "at" => "eng" }],
      "after" => { "units" => [{ "power" => "russia", "type" => "army", "at" => "mos" }] } }
  end

  def parse(data, name = "6.X.1") = described_class.parse(data, name)

  def refuses(data, pattern, name = "6.X.1")
    expect { parse(data, name) }.to raise_error(Datc::FormatError, /#{name}.*#{pattern}/)
  end

  it "builds the position, the counts, the orders, the implied disbands and the units after" do
    kase = parse(good)
    expect(kase.id).to eq("6.X.1")
    expect(kase.position.phase).to eq(:adjustment)
    expect(kase.position.ownership).to eq(mos: :russia, bud: :russia)
    expect(kase.counts).to eq(russia: { builds: 2, disbands: 0 })
    expect(kase.orders.map(&:result)).to eq(%i[succeeded ignored])
    expect(kase.orders.first.order).to eq(O::Build.new(power: :russia, at: :mos, unit_type: :army))
    expect(kase.orders.first.expected).to eq(TA::CheckResult.new(legal: true, reasons: []))
    expect(kase.implied).to eq([O::Disband.new(power: :france, at: :eng)])
    expect(kase.after).to eq([TA::Unit.new(power: :russia, type: :army, location: L.new(province: :mos))])
  end

  it "reads a fleet build with a coast, and a missing orders or implied list as empty" do
    fleet = { "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "nc" }
    kase = parse(good.merge("orders" => [{ "order" => fleet, "check" => { "legal" => true }, "result" => "succeeded" }]))
    expect(kase.orders.first.order).to eq(O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :nc))
    bare = parse(good.reject { |key, _| %w[orders implied].include?(key) })
    expect([bare.orders, bare.implied]).to eq([[], []])
  end

  it "works out the outcomes and the position after from the fixture alone" do
    kase = parse(good)
    expect(DatcAdjustment.expected_outcomes(kase)).to eq(
      [TA::Outcome.new(order: kase.orders[0].order, result: :succeeded, submitted: true, dislodged: false),
       TA::Outcome.new(order: kase.orders[1].order, result: :ignored, submitted: true, dislodged: false),
       TA::Outcome.new(order: O::Disband.new(power: :france, at: :eng), result: :disbanded, submitted: false, dislodged: false)]
    )
    expected = DatcAdjustment.expected_position(kase)
    expect(expected.phase).to eq(:adjustment)
    expect(expected.units.map { _1.location.province }).to eq([:mos])
  end

  it "refuses what is malformed, naming the case" do
    refuses(good.merge("extra" => 1), "extra")
    refuses(good.reject { |key, _| key == "counts" }, "counts")
    refuses(good.reject { |key, _| key == "after" }, "after")
    refuses(good, "doesn't match", "6.X.2")
    refuses("hold", "mapping")
    refuses(good.merge("orders" => [good["orders"][0].merge("result" => "built")]), "unknown result")
    refuses(good.merge("orders" => [good["orders"][0].merge("check" => { "legal" => false, "reason" => "bad" })]), "unknown reason")
    refuses(good.merge("orders" => [good["orders"][0].merge("order" => good["orders"][0]["order"].merge("unit_type" => "tank"))]), "tank")
    refuses(good.merge("orders" => ["build"]), "order entry")
    refuses(good.merge("orders" => [good["orders"][0].reject { |key, _| key == "check" }]), "check")
    refuses(good.merge("position" => { "units" => [] }), "ownership")
    refuses(good.merge("position" => { "units" => [], "ownership" => { "mos" => "nobody" } }), "bad position")
    refuses(good.merge("implied" => [{ "power" => "france" }]), "at")
    refuses(good.merge("implied" => ["eng"]), "implied disband")
    refuses(good.merge("counts" => { "russia" => { "builds" => 1, "disbands" => 0, "extra" => 1 } }), "extra")
    refuses(good.merge("counts" => { "russia" => { "builds" => 1 } }), "disbands")
    refuses(good.merge("after" => { "units" => [], "extra" => 1 }), "extra")
    refuses(good.merge("after" => "nothing"), "after")
  end

  it "reads only fixture files that are named in IDS (AC-7.1)" do
    names = DatcAdjustment.files.map { |path| File.basename(path, ".yml") }
    expect(names - DatcAdjustment::IDS).to eq([])
    expect(DatcAdjustment::IDS.size).to eq(20)
  end
end
