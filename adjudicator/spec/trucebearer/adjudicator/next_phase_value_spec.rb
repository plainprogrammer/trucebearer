# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# TA::NextPhase keeps every guarantee of the other stored value objects (Story 7 of spec 038).
RSpec.describe "TA::NextPhase" do
  let(:described_class) { TA::NextPhase }
  let(:eighteen) { TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] } }
  let(:final) do
    TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [], ownership: eighteen,
                     dislodged_units: [], standoffs: [])
  end
  let(:spring) do
    TA::Position.new(map: "classic", season: :spring, year: 1902, phase: :movement, units: [], ownership: {},
                     dislodged_units: [], standoffs: [])
  end
  let(:won) { described_class.new(position: final, winner: :germany, skipped: nil) }
  let(:skipped) { described_class.new(position: spring, winner: nil, skipped: :adjustment) }
  let(:plain) { described_class.new(position: spring, winner: nil, skipped: nil) }

  it "is an immutable Data class with a hash form that carries format 1 (AC-7.1)" do
    expect(skipped.to_h).to eq("format" => 1, "position" => spring.to_h, "winner" => nil, "skipped" => "adjustment")
    expect(won.to_h).to include("format" => 1, "winner" => "germany", "skipped" => nil)
    expect(skipped).to be_frozen
    expect { skipped.instance_variable_set(:@winner, :france) }.to raise_error(FrozenError)
  end

  it "round-trips through JSON, a nil winner and a nil skipped staying nil (AC-7.1)" do
    [won, skipped, plain].each do |step|
      expect(described_class.from_h(JSON.parse(JSON.generate(step.to_h)))).to eq(step)
    end
    expect(described_class.from_h(plain.to_h).winner).to be_nil
  end

  it "raises on a bad hash (AC-7.1)" do
    good = skipped.to_h
    expect { described_class.from_h(good.reject { |key, _| key == "winner" }) }.to raise_error(TA::InvalidInput, /missing key "winner"/)
    expect { described_class.from_h(good.merge("extra" => 1)) }.to raise_error(TA::InvalidInput, /unknown key "extra"/)
    expect { described_class.from_h(good.reject { |key, _| key == "format" }) }.to raise_error(TA::InvalidInput, /format/)
    expect { described_class.from_h(good.merge("format" => 2)) }.to raise_error(TA::InvalidInput, /format/)
    expect { described_class.from_h(good.merge("position" => 1)) }.to raise_error(TA::InvalidInput)
    expect { described_class.from_h(good.merge("winner" => "xyz")) }.to raise_error(TA::InvalidInput, /winner/)
    expect { described_class.from_h(good.merge("skipped" => "retreat")) }.to raise_error(TA::InvalidInput, /skipped/)
    expect { described_class.from_h(nil) }.to raise_error(TA::InvalidInput)
  end

  it "survives Marshal, and an edited payload raises (AC-7.1, AC-7.2)" do
    back = Marshal.load(Marshal.dump(won))
    expect(back).to eq(won)
    expect(back).to be_frozen
    payload = Marshal.dump(skipped).sub("adjustment", "adjustmenz")
    expect { Marshal.load(payload) }.to raise_error(TA::InvalidInput)
  end

  it "refuses each impossible object, by new, from_h and Marshal (AC-7.2)" do
    seventeen = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [],
                                 ownership: eighteen.first(17).to_h, dislodged_units: [], standoffs: [])
    standoff = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [], ownership: eighteen,
                                dislodged_units: [], standoffs: [:bur])
    dislodged = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [], ownership: eighteen,
                                 dislodged_units: [TA::DislodgedUnit.new(unit: Board.unit(:france, :army, "mun"), attacker_from: :bur, by_convoy: false)],
                                 standoffs: [])
    adjustment = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: [], ownership: eighteen,
                                  dislodged_units: [], standoffs: [])
    fall_movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement, units: [], ownership: {},
                                     dislodged_units: [], standoffs: [])
    bad = [
      { position: spring, winner: nil, skipped: :retreat },           # skipped other than :adjustment
      { position: spring, winner: :xyz, skipped: nil },               # not a power
      { position: final, winner: :germany, skipped: :adjustment },    # a winner and a skipped phase
      { position: spring, winner: :germany, skipped: nil },           # a winner whose position is not the final one
      { position: seventeen, winner: :germany, skipped: nil },        # a winner with too few centers
      { position: standoff, winner: :germany, skipped: nil },         # a final position with a standoff
      { position: dislodged, winner: :germany, skipped: nil },        # a final position with a dislodged unit
      { position: adjustment, winner: :germany, skipped: nil },       # not a retreat position
      { position: final, winner: nil, skipped: :adjustment },         # skipped but not the spring movement
      { position: fall_movement, winner: nil, skipped: :adjustment }  # skipped but the fall
    ]
    bad.each do |fields|
      expect { described_class.new(**fields) }.to raise_error(TA::InvalidInput), fields.inspect
      hash = { "format" => 1, "position" => fields[:position].to_h, "winner" => fields[:winner]&.to_s, "skipped" => fields[:skipped]&.to_s }
      expect { described_class.from_h(hash) }.to raise_error(TA::InvalidInput), hash.inspect
    end
    expect { described_class.new(position: final, winner: :france, skipped: nil) }.to raise_error(TA::InvalidInput, /centers/)
  end

  it "accepts a retreat position with no winner and no skipped phase (AC-7.2)" do
    expect(described_class.new(position: final, winner: nil, skipped: nil).winner).to be_nil
  end

  it "leaves the hash form of a position alone, pinned by a literal (AC-7.3)" do
    expect(spring.to_h).to eq("format" => 1, "map" => "classic", "season" => "spring", "year" => 1902, "phase" => "movement",
                              "units" => [], "ownership" => {}, "dislodged_units" => [], "standoffs" => [])
  end
end
