# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Every Ruby example in docs/interface.md under "## Adjustments" (AC-10.1), built as the document builds it.
RSpec.describe "docs/interface.md examples: adjustments" do
  let(:board) do
    ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
  end
  let(:army) { ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) } }
  let(:russia) { board.([], { mos: :russia, sev: :russia, stp: :russia, war: :russia }) }
  let(:france) { board.([army.(:france, :par), army.(:france, :pic)], { par: :france }) }
  let(:germany) { board.([army.(:germany, :pru), army.(:germany, :sil)], { kie: :germany, mun: :germany, war: :germany }) }

  it "counts what each power owes" do
    expect(TA.adjustment_counts(france).find { _1.power == :france })
      .to eq(TA::AdjustmentCount.new(power: :france, centers: 1, units: 2, builds: 0, disbands: 1))
    expect(TA.adjustment_counts(germany).find { _1.power == :germany }.builds).to eq(1)
    expect(TA.adjustment_counts(france).map(&:power).size).to eq(7)
  end

  it "captures the centers that hold a unit after a fall" do
    fall = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [army.(:germany, :bel)], ownership: {}, dislodged_units: [], standoffs: [])
    expect(TA.capture_centers(fall).ownership).to eq(bel: :germany)
  end

  it "gives the hash form of a build" do
    expect(O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc).to_h)
      .to eq("format" => 1, "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "sc")
  end

  it "checks builds and disbands" do
    expect(TA.check(russia, O::Build.new(power: :russia, at: :stp, unit_type: :fleet)).reasons).to eq([:coast_required])
    expect(TA.check(russia, O::Build.new(power: :russia, at: :bel, unit_type: :army)).reasons).to eq([:not_home_center])
    expect(TA.check(france, O::Disband.new(power: :france, at: :gol)).reasons).to eq([:no_such_unit])
    expect(TA.check(france, O::Disband.new(power: :france, at: :pic)).legal).to be(true)
  end

  it "lists legal builds and disbands" do
    expect(TA.legal_builds(russia, :russia).map { [_1.at, _1.unit_type, _1.coast] })
      .to eq([[:mos, :army, nil], [:sev, :army, nil], [:sev, :fleet, nil], [:stp, :army, nil], [:stp, :fleet, :nc], [:stp, :fleet, :sc], [:war, :army, nil]])
    expect(TA.legal_orders(france, army.(:france, :par))).to eq([O::Disband.new(power: :france, at: :par)])
    expect(TA.legal_orders(germany, army.(:germany, :pru))).to eq([])
  end

  it "adjudicates builds, an ignored build and civil disorder, and raises for a wrong class" do
    build = ->(province) { O::Build.new(power: :germany, at: province, unit_type: :army) }
    result = TA.adjudicate(germany, [build.(:war), build.(:kie), build.(:mun)])
    expect(result.outcomes.map(&:result)).to eq(%i[void succeeded ignored])
    expect(result.position.units.map { _1.location.province }).to eq(%i[kie pru sil])
    expect(TA.adjudicate(france, []).outcomes.map { [_1.order.at, _1.result, _1.submitted] }).to eq([[:pic, :disbanded, false]])
    twice = [O::Disband.new(power: :france, at: :pic), O::Disband.new(power: :france, at: :pic)]
    expect(TA.adjudicate(france, twice).outcomes.map(&:result)).to eq(%i[disbanded ignored])
    expect { TA.adjudicate(nil, []) }.to raise_error(TA::InvalidInput)
    expect(TA::Adjudication.from_h(JSON.parse(JSON.generate(TA.adjudicate(germany, [build.(:kie)]).to_h))).position.units.size).to eq(3)
  end
end
