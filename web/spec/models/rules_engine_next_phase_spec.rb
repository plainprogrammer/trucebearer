require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 046 D3, AC-8.4: the phase that follows a reveal is the gem's next-phase step, read through the one door.
RSpec.describe RulesEngine, ".next_phase" do
  include RulesHelpers

  it "opens the fall after a spring result with no dislodged unit" do
    result = RulesEngine.adjudicate(RulesEngine.starting_position, [ move(:england, :lon, :nth) ])
    step = RulesEngine.next_phase(result.position)

    expect([ step.position.season, step.position.phase, step.winner, step.skipped ]).to eq([ :fall, :movement, nil, nil ])
    expect(step.position.units.map { |unit| unit.location.province }).to include(:nth)
  end

  it "keeps a retreat position that holds a dislodged unit as it is" do
    retreat = rules_position(units: [ [ :germany, :army, :vie ] ], phase: "retreat",
                             dislodged: [ [ :austria, :army, :vie, :boh ] ])

    expect(RulesEngine.next_phase(retreat).position).to eq(retreat)
  end

  it "goes from a fall retreat phase to the adjustment phase when a power has a build and a free home center" do
    over = rules_position(units: [ [ :germany, :army, :pru ] ], ownership: { kie: :germany, mun: :germany, war: :germany },
                          season: "fall", phase: "retreat")

    expect(RulesEngine.next_phase(over).position.phase).to eq(:adjustment)
  end

  it "reports the skipped adjustment phase" do
    balanced = rules_position(units: [ [ :france, :army, :par ] ], ownership: { par: :france }, season: "fall", phase: "retreat")
    step = RulesEngine.next_phase(balanced)

    expect([ step.position.season, step.position.year, step.position.phase, step.skipped ]).to eq([ :spring, 1902, :movement, :adjustment ])
  end

  it "names a winner and leaves the final fall retreat position" do
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
    over = rules_position(units: [], ownership: owned, season: "fall", phase: "retreat")
    step = RulesEngine.next_phase(over)

    expect([ step.winner, step.position.phase ]).to eq([ :germany, :retreat ])
  end

  it "gives the same answer when asked again of the same position" do
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
    over = rules_position(units: [], ownership: owned, season: "fall", phase: "retreat")

    expect(RulesEngine.next_phase(over)).to eq(RulesEngine.next_phase(over))
  end

  it "raises InvalidInput for a movement position or for nil" do
    expect { RulesEngine.next_phase(RulesEngine.starting_position) }.to raise_error(RulesEngine::InvalidInput)
    expect { RulesEngine.next_phase(nil) }.to raise_error(RulesEngine::InvalidInput)
  end

  it "no longer has the playtest's own rule (AC-8.4)" do
    expect(RulesEngine).not_to respond_to(:next_movement_position)
  end
end
