# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# TA.adjustment_counts (Story 1 of spec 037). The first example is the first spec of the feature.
RSpec.describe "TA.adjustment_counts" do
  let(:six_j_one) do
    adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")],
                     ownership: { par: :france })
  end

  it "counts a power that must disband one unit, and lists all seven powers (AC-1.1)" do
    counts = TA.adjustment_counts(six_j_one)
    expect(counts.map(&:power)).to eq(%i[austria england france germany italy russia turkey])
    expect(counts.find { _1.power == :france })
      .to eq(TA::AdjustmentCount.new(power: :france, centers: 1, units: 2, builds: 0, disbands: 1))
    (counts - [counts.find { _1.power == :france }]).each do |entry|
      expect([entry.centers, entry.units, entry.builds, entry.disbands]).to eq([0, 0, 0, 0])
    end
  end

  it "counts a power that may build one unit (AC-1.2)" do
    position = adjustment_board(units: [Board.unit(:germany, :army, "pru"), Board.unit(:germany, :army, "sil")],
                                ownership: { kie: :germany, mun: :germany, war: :germany })
    expect(count_of(position, :germany)).to eq(TA::AdjustmentCount.new(power: :germany, centers: 3, units: 2, builds: 1, disbands: 0))
  end

  it "has neither builds nor disbands when centers equal units (AC-1.3)" do
    position = adjustment_board(units: [Board.unit(:italy, :army, "rom")], ownership: { rom: :italy })
    expect(count_of(position, :italy).then { [_1.builds, _1.disbands] }).to eq([0, 0])
  end

  it "answers for a position of any phase and doesn't count dislodged units (AC-1.1)" do
    movement = Board.position(Board.unit(:france, :army, "par"))
    expect(count_of(movement, :france).units).to eq(1)
    retreat = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [Board.unit(:france, :army, "par")],
                               ownership: { par: :france }, standoffs: [],
                               dislodged_units: [TA::DislodgedUnit.new(unit: Board.unit(:france, :army, "pic"), attacker_from: :bel, by_convoy: false)])
    expect(count_of(retreat, :france)).to eq(TA::AdjustmentCount.new(power: :france, centers: 1, units: 1, builds: 0, disbands: 0))
  end

  it "refuses an argument that isn't a position, naming it (AC-2.6)" do
    expect { TA.adjustment_counts(nil) }.to raise_error(TA::InvalidInput, /position.*nil/)
    expect { TA.adjustment_counts("x") }.to raise_error(TA::InvalidInput, /"x"/)
  end
end
