# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"
require_relative "../../support/retreating"

# TA.next_phase (spec 038). The first half is the retreat and adjustment phases and the inputs the step
# refuses; the second half is the end of a fall.
RSpec.describe "TA.next_phase" do
  def retreat(units: [], ownership: {}, dislodged: [], standoffs: [], season: :spring, year: 1901)
    TA::Position.new(map: "classic", season: season, year: year, phase: :retreat, units: units, ownership: ownership,
                     dislodged_units: dislodged, standoffs: standoffs)
  end

  def adjustment(units: [], ownership: {}, dislodged: [], standoffs: [], season: :fall, year: 1901)
    TA::Position.new(map: "classic", season: season, year: year, phase: :adjustment, units: units, ownership: ownership,
                     dislodged_units: dislodged, standoffs: standoffs)
  end

  def unit(power, type, at) = Board.unit(power, type, at)
  let(:eighteen) { TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] } }

  describe "a spring retreat position with no dislodged units" do
    let(:given) do
      retreat(units: [unit(:france, :army, "par")], ownership: { par: :france }, standoffs: [:bur])
    end

    it "gives the fall of the same year in the movement phase, without the standoff (AC-1.1)" do
      step = TA.next_phase(given)
      expect(step).to be_a(TA::NextPhase)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                                   units: [unit(:france, :army, "par")], ownership: { par: :france },
                                                   dislodged_units: [], standoffs: []))
      expect(step.winner).to be_nil
      expect(step.skipped).to be_nil
    end

    it "is deterministic, and leaves the given position alone (AC-1.2, AC-6.4)" do
      first = TA.next_phase(given)
      expect(TA.next_phase(given)).to eq(first)
      expect(TA.next_phase(TA::Position.from_h(JSON.parse(JSON.generate(given.to_h))))).to eq(first)
      expect(given.phase).to eq(:retreat)
      expect(given.standoffs).to eq([:bur])
    end
  end

  describe "a retreat position that still has dislodged units" do
    let(:fallen) { [Retreating.dislodged_unit(:germany, :army, "mun", :bur)] }

    it "comes back unchanged in the spring, with nothing skipped and nobody won (AC-2.1)" do
      given = retreat(units: [unit(:france, :army, "mun")], ownership: { mun: :germany }, dislodged: fallen, standoffs: [:ruh])
      step = TA.next_phase(given)
      expect(step.position).to eq(given)
      expect([step.winner, step.skipped]).to eq([nil, nil])
    end

    it "comes back unchanged in the fall, with no ownership change yet (AC-2.2, AC-2.5)" do
      given = retreat(units: [unit(:france, :army, "mun")], ownership: { mun: :germany }, dislodged: fallen, season: :fall)
      step = TA.next_phase(given)
      expect(step.position).to eq(given)
      expect(step.position.ownership).to eq(mun: :germany)
    end

    it "is what TA.adjudicate gives for a movement phase in which a unit was dislodged (AC-2.1)" do
      movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
                                  units: [unit(:austria, :army, "vie"), unit(:germany, :army, "boh"), unit(:germany, :army, "tyr")],
                                  ownership: {}, dislodged_units: [], standoffs: [])
      moved = TA.adjudicate(movement, [O::Hold.new(power: :austria, at: :vie),
                                       O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
                                       O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)])
      expect(moved.position.dislodged_units).not_to be_empty
      expect(TA.next_phase(moved.position).position).to eq(moved.position)
    end
  end

  describe "a spring retreat phase that is over" do
    it "gives the fall movement phase, whether the phase was played or never needed (AC-2.3, AC-2.4)" do
      movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
                                  units: [unit(:austria, :army, "vie"), unit(:germany, :army, "boh")],
                                  ownership: { vie: :austria }, dislodged_units: [], standoffs: [])
      never_needed = TA.adjudicate(movement, []).position # nobody dislodged: a retreat position, empty
      expect(never_needed.phase).to eq(:retreat)
      step = TA.next_phase(never_needed)
      expect([step.position.season, step.position.year, step.position.phase]).to eq([:fall, 1901, :movement])
      expect(step.position.units).to eq(never_needed.units)
      expect(step.position.ownership).to eq(vie: :austria)

      fallen = retreat(units: [unit(:france, :army, "mun")], ownership: { mun: :germany },
                       dislodged: [Retreating.dislodged_unit(:germany, :army, "mun", :bur)])
      played = TA.adjudicate(fallen, [O::Retreat.new(power: :germany, at: :mun, destination: L.new(province: :ruh))]).position
      expect(played.dislodged_units).to be_empty
      after = TA.next_phase(played)
      expect([after.position.season, after.position.phase]).to eq([:fall, :movement])
      expect(after.position.units.map { [_1.power, _1.location.province] }).to contain_exactly([:france, :mun], [:germany, :ruh])
      expect(after.position.ownership).to eq(mun: :germany) # nothing is captured in the spring
      expect([after.winner, after.skipped]).to eq([nil, nil])
    end

    it "makes no solo victory in the spring, whatever a power owns (AC-2.6)" do
      step = TA.next_phase(retreat(ownership: eighteen))
      expect(step.winner).to be_nil
      expect(step.position.phase).to eq(:movement)
    end
  end

  describe "an adjustment position, read as over (spec 037 D11)" do
    it "gives the spring of the next year in the movement phase (AC-4.1)" do
      given = adjustment(units: [unit(:france, :army, "par"), unit(:france, :army, "bre")], ownership: { par: :france, bre: :france })
      step = TA.next_phase(given)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :spring, year: 1902, phase: :movement,
                                                   units: given.units, ownership: given.ownership, dislodged_units: [], standoffs: []))
      expect([step.winner, step.skipped]).to eq([nil, nil])
    end

    it "drops a stale dislodged unit and standoff (AC-4.2)" do
      stale = adjustment(units: [unit(:france, :army, "bur")], dislodged: [Retreating.dislodged_unit(:germany, :army, "bur", :mun)], standoffs: [:pic])
      step = TA.next_phase(stale)
      expect([step.position.dislodged_units, step.position.standoffs]).to eq([[], []])
      expect(step.position.units).to eq(stale.units)
    end

    it "does not look at the season (AC-4.3)" do
      step = TA.next_phase(adjustment(season: :spring, year: 1905))
      expect([step.position.season, step.position.year, step.position.phase]).to eq([:spring, 1906, :movement])
    end

    it "makes no solo victory here, even with 18 centers (AC-4.4)" do
      step = TA.next_phase(adjustment(ownership: eighteen))
      expect(step.winner).to be_nil
      expect(step.position.ownership).to eq(eighteen)
    end
  end

  describe "the inputs it refuses (AC-6.1, AC-6.2, AC-6.3)" do
    it "raises for a value that is not a position, naming it" do
      [nil, {}, TA::Map.classic.starting_position.to_h, "retreat"].each do |bad|
        expect { TA.next_phase(bad) }.to raise_error(TA::InvalidInput, /position.*#{Regexp.escape(bad.inspect)}/)
      end
    end

    it "raises for a movement-phase position, the starting position among them, and says why" do
      [TA::Map.classic.starting_position, Board.position(unit(:france, :army, "par"))].each do |movement|
        expect { TA.next_phase(movement) }.to raise_error(TA::InvalidInput, /movement.*not the end of a phase/)
      end
    end

    it "raises for nothing else: a retreat or adjustment position of either season gives an answer (the fall step is below)" do
      pending_retreat = ->(season) { retreat(season: season, dislodged: [Retreating.dislodged_unit(:germany, :army, "mun", :bur)]) }
      [retreat(season: :spring), adjustment(season: :spring), adjustment(season: :fall),
       pending_retreat.(:spring), pending_retreat.(:fall)].each do |position|
        expect { TA.next_phase(position) }.not_to raise_error
      end
    end
  end

  describe "the end of a fall" do
    def fall(units: [], ownership: {}, standoffs: [], dislodged: [])
      retreat(units: units, ownership: ownership, standoffs: standoffs, dislodged: dislodged, season: :fall)
    end
    let(:france) { fall(units: [unit(:france, :army, "par"), unit(:france, :army, "pic")], ownership: { par: :france }) } # a disband is due
    let(:germany) { fall(units: [unit(:germany, :army, "pru"), unit(:germany, :army, "sil")], ownership: { kie: :germany, mun: :germany, war: :germany }) } # a build, Kiel free

    it "captures a center that holds a unit, and keeps every other owner (AC-3.1)" do
      given = fall(units: [unit(:germany, :army, "bel"), unit(:france, :army, "mun")], ownership: { mun: :germany, ber: :germany })
      expect(TA.next_phase(given).position.ownership).to eq(bel: :germany, ber: :germany, mun: :france)
    end

    it "opens the adjustment phase when a power has a disband due (AC-3.2)" do
      step = TA.next_phase(france)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment,
                                                   units: france.units, ownership: { par: :france }, dislodged_units: [], standoffs: []))
      expect([step.winner, step.skipped]).to eq([nil, nil])
    end

    it "opens it when a power has a build due and a free home center (AC-3.3)" do
      expect(TA.next_phase(germany).position.phase).to eq(:adjustment)
    end

    it "skips it when every power has as many units as centers (AC-3.4)" do
      balanced = fall(units: [unit(:france, :army, "par")], ownership: { par: :france })
      step = TA.next_phase(balanced)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :spring, year: 1902, phase: :movement,
                                                   units: balanced.units, ownership: { par: :france }, dislodged_units: [], standoffs: []))
      expect([step.winner, step.skipped]).to eq([nil, :adjustment])
    end

    it "skips it when the only builds owed have no free home center, though the count still shows them (AC-3.5)" do
      crowded = fall(units: %w[par bre mar].map { unit(:france, :army, _1) }, ownership: { par: :france, bre: :france, mar: :france, bel: :france })
      step = TA.next_phase(crowded)
      expect([step.position.season, step.position.year, step.position.phase, step.skipped]).to eq([:spring, 1902, :movement, :adjustment])
      count = TA.adjustment_counts(TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: crowded.units,
                                                    ownership: crowded.ownership, dislodged_units: [], standoffs: [])).find { _1.power == :france }
      expect(count.builds).to eq(1)
      no_home = fall(units: [], ownership: { bel: :france, spa: :france }) # two builds owed, no home center owned
      expect(TA.next_phase(no_home).skipped).to eq(:adjustment)
    end

    it "plays it when one power can build and another can't (AC-3.6)" do
      mixed = fall(units: %w[par bre mar].map { unit(:france, :army, _1) } + %w[rom ven].map { unit(:italy, :army, _1) },
                   ownership: { par: :france, bre: :france, mar: :france, bel: :france, nap: :italy, rom: :italy, ven: :italy })
      expect(TA.next_phase(mixed).position.phase).to eq(:adjustment)
    end

    it "plays it when a power has units and no centers (AC-3.7)" do
      expect(TA.next_phase(fall(units: [unit(:france, :army, "bur"), unit(:france, :army, "pic")])).position.phase).to eq(:adjustment)
    end

    it "carries the board of spec 037 AC-2.5 through the flow (AC-3.8, AC-4.5)" do
      movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                  units: [Board.unit(:france, :army, "bur"), Board.unit(:france, :army, "pic"), Board.unit(:france, :army, "par"),
                                          Board.unit(:france, :fleet, "bre"), Board.unit(:germany, :army, "bel")],
                                  ownership: { par: :france, bre: :france, mar: :france, spa: :france, bel: :germany, ber: :germany, kie: :germany, mun: :germany },
                                  dislodged_units: [], standoffs: [])
      moved = TA.adjudicate(movement, [O::Hold.new(power: :germany, at: :bel),
                                       O::Move.new(power: :france, at: :pic, destination: L.new(province: :bel)),
                                       O::SupportMove.new(power: :france, at: :bur, from: :pic, to: :bel)])
      pending = TA.next_phase(moved.position)
      expect(pending.position).to eq(moved.position) # a unit was dislodged: the retreat phase is next
      retreated = TA.adjudicate(pending.position, [])
      step = TA.next_phase(retreated.position)
      expect([step.position.season, step.position.year, step.position.phase]).to eq([:fall, 1901, :adjustment])
      expect(step.position.ownership[:bel]).to eq(:france)
      france = TA.adjustment_counts(step.position).find { _1.power == :france }
      expect([france.centers, france.units, france.builds, france.disbands]).to eq([5, 4, 1, 0])

      built = TA.adjudicate(step.position, [O::Build.new(power: :france, at: :mar, unit_type: :army)]) # AC-4.5
      expect(built.outcomes.first.result).to eq(:succeeded)
      next_year = TA.next_phase(built.position)
      expect([next_year.position.season, next_year.position.year, next_year.position.phase]).to eq([:spring, 1902, :movement])
      expect(next_year.position.units.any? { _1.power == :france && _1.location.province == :mar }).to be(true)
      expect(next_year.position.ownership.values.count(:france)).to eq(5)
    end

    it "changes only the ownership, whichever position it gives (AC-3.9)" do
      [france, germany, fall(units: [unit(:france, :army, "par")], ownership: { par: :france })].each do |given|
        step = TA.next_phase(given)
        expect(step.position.units).to eq(given.units)
        expect(step.position.ownership).to eq(TA.capture_centers(given).ownership)
        expect(step.position.year).to eq(given.year).or eq(given.year + 1)
      end
    end

    it "drops a standoff in every next position (AC-3.10)" do
      expect(TA.next_phase(fall(units: france.units, ownership: { par: :france }, standoffs: [:bur])).position.standoffs).to eq([])
      expect(TA.next_phase(fall(units: [unit(:france, :army, "par")], ownership: { par: :france }, standoffs: [:bur])).position.standoffs).to eq([])
    end

    it "gives an answer for any fall retreat position that has no dislodged unit (AC-6.3)" do
      [fall, fall(standoffs: [:bur]), fall(ownership: eighteen)].each { |position| expect { TA.next_phase(position) }.not_to raise_error }
    end
  end

  describe "the solo victory (D5)" do
    def fall(units: [], ownership: {}, standoffs: [])
      retreat(units: units, ownership: ownership, standoffs: standoffs, season: :fall)
    end
    let(:first_seventeen) { eighteen.first(17).to_h }

    it "is won by a power that owns 18 centers after the ownership change, with no adjustment phase (AC-5.1)" do
      step = TA.next_phase(fall(ownership: eighteen, standoffs: [:bur]))
      expect(step.winner).to eq(:germany)
      expect(step.skipped).to be_nil
      expect(step.position).to eq(retreat(ownership: eighteen, season: :fall)) # final: the fall retreat position, no standoff
    end

    it "is won by the 18th center taken this fall (AC-5.2)" do
      nap = unit(:germany, :army, "nap")
      step = TA.next_phase(fall(units: [nap], ownership: first_seventeen))
      expect(step.winner).to eq(:germany)
      expect(step.position.ownership).to eq(first_seventeen.merge(nap: :germany))
    end

    it "counts after the ownership change: a power at 18 that loses one to a captor is not the winner (AC-5.3)" do
      german = %w[mun kie ber sil boh tyr].map { unit(:germany, :army, _1) }
      movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                  units: german + %w[bur ruh].map { unit(:france, :army, _1) },
                                  ownership: eighteen, dislodged_units: [], standoffs: [])
      moved = TA.adjudicate(movement, [O::Move.new(power: :france, at: :bur, destination: L.new(province: :mun)),
                                       O::SupportMove.new(power: :france, at: :ruh, from: :bur, to: :mun)])
      expect(moved.position.dislodged_units.map { _1.unit.location.province }).to eq([:mun])
      pending = TA.next_phase(moved.position)
      expect(pending.position).to eq(moved.position)
      settled = TA.adjudicate(pending.position, [])
      expect(settled.outcomes.map { [_1.order.class, _1.result] }).to eq([[O::Disband, :disbanded]])
      step = TA.next_phase(settled.position)
      expect(step.position.ownership[:mun]).to eq(:france)
      expect(step.position.ownership.values.count(:germany)).to eq(17)
      expect(step.winner).to be_nil
    end

    it "does not win with 17 and 16 centers, and goes on to Story 3's choice (AC-5.4)" do
      sixteen = (TA::Map.classic.supply_centers - first_seventeen.keys).first(16).to_h { [_1, :italy] }
      step = TA.next_phase(fall(ownership: first_seventeen.merge(sixteen)))
      expect(step.winner).to be_nil
      expect(step.position.phase).to eq(:adjustment)
    end

    it "gives no adjustment phase to a won game, whatever is due (AC-5.5)" do
      # Germany owns 18 centers and has 19 armies (a disband is due), and Italy owns two home centers and has no unit (builds are due).
      germans = %w[boh bur pic gas ruh sil gal tyr pie tus apu alb arm fin lvn pru ukr wal yor].map { unit(:germany, :army, _1) }
      step = TA.next_phase(fall(units: germans, ownership: eighteen.merge(rom: :italy, ven: :italy)))
      expect(step.winner).to eq(:germany)
      expect(step.position.phase).to eq(:retreat)
      expect(step.skipped).to be_nil
    end

    it "gives the same answer for the final position it gave (AC-5.6)" do
      first = TA.next_phase(fall(units: [unit(:germany, :army, "nap")], ownership: first_seventeen))
      expect(TA.next_phase(first.position)).to eq(first)
    end
  end
end
