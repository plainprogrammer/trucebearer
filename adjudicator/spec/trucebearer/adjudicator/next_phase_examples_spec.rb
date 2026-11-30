# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Every Ruby example in docs/interface.md under "## The next phase" (AC-10.1), built as the document builds it.
RSpec.describe "docs/interface.md examples: the next phase" do
  let(:board) do
    ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
  end
  let(:army) { ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) } }
  let(:france) { board.([army.(:france, :par), army.(:france, :pic)], { par: :france }) }
  let(:germany) { board.([army.(:germany, :pru), army.(:germany, :sil)], { kie: :germany, mun: :germany, war: :germany }) }
  let(:balanced) { board.([army.(:france, :par)], { par: :france }) }
  # The same positions at the end of a fall's retreat phase.
  let(:over) { ->(position) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: position.units, ownership: position.ownership, dislodged_units: [], standoffs: []) } }

  it "gives the adjustment phase, or skips it" do
    step = TA.next_phase(over.(france))
    expect([step.position.phase, step.position.season, step.skipped, step.winner]).to eq([:adjustment, :fall, nil, nil])
    expect(TA.next_phase(over.(germany)).position.phase).to eq(:adjustment)
    step = TA.next_phase(over.(balanced))
    expect([step.position.season, step.position.year, step.position.phase, step.skipped]).to eq([:spring, 1902, :movement, :adjustment])
  end

  it "has a hash form that round-trips" do
    step = TA.next_phase(over.(balanced))
    expect(step.to_h.keys).to eq(%w[format position winner skipped])
    expect(TA::NextPhase.from_h(JSON.parse(JSON.generate(step.to_h)))).to eq(step)
  end

  it "reads the threshold from the map, and names the winner" do
    expect(TA::Map.classic.victory_centers).to eq(18)
    owned = TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] }
    step = TA.next_phase(over.(board.([], owned)))
    expect([step.winner, step.position.phase, step.skipped]).to eq([:germany, :retreat, nil])
    expect(TA.next_phase(step.position)).to eq(step)
  end

  it "raises for a movement position and for a value that is not a position" do
    expect { TA.next_phase(TA::Map.classic.starting_position) }.to raise_error(TA::InvalidInput)
    expect { TA.next_phase(nil) }.to raise_error(TA::InvalidInput)
  end

  it "plays the flow: a retreat position with a dislodged unit comes back, an adjusted year goes on" do
    movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
                                units: [army.(:austria, :vie), army.(:germany, :boh), army.(:germany, :tyr)], ownership: {}, dislodged_units: [], standoffs: [])
    moved = TA.adjudicate(movement, [O::Hold.new(power: :austria, at: :vie), O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
                                     O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)])
    expect(TA.next_phase(moved.position).position).to eq(moved.position)
    after = TA.next_phase(TA.adjudicate(moved.position, []).position)
    expect([after.position.season, after.position.phase]).to eq([:fall, :movement])
    adjusted = TA.adjudicate(TA.next_phase(over.(france)).position, [])
    expect(TA.next_phase(adjusted.position).position.year).to eq(1902)
  end

  it "is documented: the section exists, and the old promises are gone (AC-10.2)" do
    text = File.read(File.expand_path("../../../docs/interface.md", __dir__))
    expect(text).to include("## The next phase")
    expect(text).not_to match(/until #38 arrives/i)
    expect(text).not_to match(/is #38's|which #38 calls|\(#38\) calls/)
    expect(text).to include("`Map#victory_centers`")
  end
end
