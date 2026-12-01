require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 029 AC-2.1, AC-2.2: a reveal applies the rules. A supported attack dislodges a holding unit.
RSpec.describe Phase, "#reveal! with the real engine" do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "germany").game }
  let(:revealed) do
    reveal_position!(game, units: [ %i[germany army mun], %i[germany army ruh], %i[france army bur] ],
                           orders: [ [ :move, :germany, :mun, { destination: { "province" => "bur", "coast" => nil } } ],
                                     [ :support_move, :germany, :ruh, { from: "mun", to: "bur" } ],
                                     [ :hold, :france, :bur ] ])
  end

  def outcome(power, province) = revealed.adjudication.to_h["outcomes"].find { |o| o["order"]["power"] == power && o["order"]["at"] == province }

  it "dislodges France's army in Burgundy, and says so in the stored result (AC-2.1)" do
    expect(outcome("germany", "mun")["result"]).to eq("succeeded")
    expect(outcome("germany", "ruh")["result"]).to eq("given")
    expect(outcome("france", "bur")).to include("result" => "held", "dislodged" => true)
    position = revealed.adjudication.to_h["position"]
    expect(position["dislodged_units"]).to eq([ { "unit" => unit_hash(:france, :army, :bur), "attacker_from" => "mun", "by_convoy" => false } ])
  end

  it "opens the retreat phase of the same season and year, with the dislodged unit in its position (AC-1.1)" do
    revealed
    upcoming = game.open_phase

    expect([ upcoming.title, upcoming.number ]).to eq([ "Spring 1901 · Retreat", 2 ])
    expect(upcoming.position.to_h["dislodged_units"].map { |entry| entry["unit"] }).to eq([ unit_hash(:france, :army, :bur) ])
    units = upcoming.position.to_h["units"].map { |u| [ u["power"], u.dig("location", "province") ] }
    expect(units).to include([ "germany", "bur" ])
    expect(units).not_to include([ "france", "bur" ])
  end

  it "stores the gem's documented hash form, which loads back to an equal result (AC-2.2)" do
    raw = Phase.connection.select_value("SELECT adjudication FROM phases WHERE id = #{revealed.id}")
    expect(JSON.parse(raw)).to include("format" => 1).and include("outcomes", "paradox", "position")
    expect(Phase.find(revealed.id).adjudication).to eq(revealed.adjudication)
    expect(RulesEngine.load_adjudication(JSON.parse(raw))).to eq(revealed.adjudication)
  end


  # Spec 046: the phase that follows a reveal is the gem's next-phase step. A retreat is saved through the seat (AC-1.2); the cases with a
  # saved build are with the adjustment stories.
  describe "the sequence (spec 046 Story 1)" do
    let(:farm) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] } }

    def next_titles = game.phases.map(&:title)

    it "goes from a spring with nobody dislodged straight to the fall movement phase, with no retreat phase between (AC-1.1a)" do
      reveal_position!(game, units: [ %i[england fleet lon] ], orders: [ [ :move, :england, :lon, { destination: { "province" => "nth", "coast" => nil } } ] ])

      expect(next_titles).to eq([ "Spring 1901 · Movement", "Fall 1901 · Movement" ])
    end

    it "disbands a dislodged unit that has no order, and opens the fall movement phase after a spring retreat (AC-1.2, AC-1.4 with no saved order)" do
      reveal_position!(game, units: [ %i[germany army vie] ], orders: [], phase: "retreat", dislodged: [ %i[austria army vie boh] ])
      upcoming = game.open_phase

      expect(upcoming.title).to eq("Fall 1901 · Movement")
      expect(upcoming.position.to_h["units"].map { |u| u["power"] }).to eq([ "germany" ])
      outcome = game.phases.first.adjudication.to_h["outcomes"].first
      expect([ outcome["order"]["type"], outcome["order"]["power"], outcome["submitted"] ]).to eq([ "disband", "austria", false ])
    end

    def units_of(phase) = phase.position.units.map { |u| [ u.power.to_s, u.location.province.to_s ] }

    it "puts a unit that retreated at its destination and opens the fall movement phase after a spring retreat (AC-1.2, saved retreat)" do
      retreat = [ :retreat, :austria, :vie, { destination: { "province" => "bud", "coast" => nil } } ]
      revealed = reveal_position!(game, units: [ %i[germany army vie] ], orders: [ retreat ], phase: "retreat", dislodged: [ %i[austria army vie boh] ])
      upcoming = game.open_phase
      outcome = revealed.adjudication.to_h["outcomes"].first

      expect([ outcome["order"]["type"], outcome["result"], outcome["submitted"] ]).to eq([ "retreat", "succeeded", true ])
      expect(upcoming.title).to eq("Fall 1901 · Movement")
      expect(units_of(upcoming)).to match_array([ %w[germany vie], %w[austria bud] ])
      expect(upcoming.position.dislodged_units).to be_empty
    end

    it "puts a unit that retreated at its destination after a fall retreat, and opens the phase the gem names, with the center owned (AC-1.2, AC-1.3)" do
      retreat = [ :retreat, :austria, :vie, { destination: { "province" => "bud", "coast" => nil } } ]
      reveal_position!(game, units: [ %i[germany army vie] ], orders: [ retreat ], season: "fall", phase: "retreat",
                             dislodged: [ %i[austria army vie boh] ], ownership: { vie: :austria, tri: :austria })
      upcoming = game.open_phase

      expect(upcoming.title).to eq("Fall 1901 · Adjustment")
      expect(units_of(upcoming)).to match_array([ %w[germany vie], %w[austria bud] ])
      expect(upcoming.position.ownership).to include(bud: :austria, vie: :germany)
    end

    it "disbands a retreating unit that was ordered to disband (AC-1.2)" do
      reveal_position!(game, units: [ %i[germany army vie] ], orders: [ [ :disband, :austria, :vie ] ], phase: "retreat", dislodged: [ %i[austria army vie boh] ])

      expect(units_of(game.open_phase)).to eq([ %w[germany vie] ])
    end

    it "opens the adjustment phase after a fall retreat phase when a power has a build and a free home center (AC-1.2)" do
      reveal_position!(game, units: [ %i[germany army pru] ], orders: [], season: "fall", phase: "retreat",
                             ownership: { kie: :germany, mun: :germany, war: :germany })

      expect(next_titles).to eq([ "Fall 1901 · Retreat", "Fall 1901 · Adjustment" ])
      expect(game.adjustment_skipped?).to be(false)
    end

    it "owns a center a power took in the fall, with no host edit (AC-1.3)" do
      reveal_position!(game, units: [ %i[germany army ruh] ], season: "fall",
                             orders: [ [ :move, :germany, :ruh, { destination: { "province" => "hol", "coast" => nil } } ] ])

      expect(game.open_phase.position.ownership[:hol]).to eq(:germany)
    end

    it "opens the spring of the next year after an adjustment phase, with every unit that stood and no build made for an unordered build (AC-1.4)" do
      reveal_position!(game, units: [ %i[germany army pru] ], orders: [], season: "fall", phase: "adjustment",
                             ownership: { kie: :germany, mun: :germany, war: :germany })
      upcoming = game.open_phase

      expect([ upcoming.title, upcoming.position.units.size ]).to eq([ "Spring 1902 · Movement", 1 ])
    end

    it "puts a saved build on the board and opens the spring of the next year with the built unit (AC-3.9, AC-1.4 with a saved build)" do
      build = [ :build, :germany, :kie, { unit_type: "fleet", coast: nil } ]
      reveal_position!(game, units: [ %i[germany army pru] ], orders: [ build ], season: "fall", phase: "adjustment",
                             ownership: { kie: :germany, mun: :germany, war: :germany })
      upcoming = game.open_phase

      expect([ upcoming.title, game.over? ]).to eq([ "Spring 1902 · Movement", false ])
      expect(units_of(upcoming)).to match_array([ %w[germany pru], %w[germany kie] ])
      expect(upcoming.position.units.find { |unit| unit.location.province == :kie }.type).to eq(:fleet)
    end

    it "builds a fleet on a split coast with the coast it was ordered on (AC-3.9)" do
      build = [ :build, :russia, :stp, { unit_type: "fleet", coast: "sc" } ]
      reveal_position!(game, units: [ %i[russia army pru] ], orders: [ build ], season: "fall", phase: "adjustment",
                             ownership: { stp: :russia, mos: :russia })
      built = game.open_phase.position.units.find { |unit| unit.location.province == :stp }

      expect([ built.type, built.location.coast ]).to eq([ :fleet, :sc ])
    end

    it "adjudicates an adjustment phase nobody entered, and civil disorder removes the surplus unit (AC-1.5)" do
      revealed = reveal_position!(game, units: [ %i[france army par], %i[france army mar] ], orders: [], season: "fall", phase: "adjustment",
                                        ownership: { par: :france })
      implied = revealed.adjudication.to_h["outcomes"].select { |o| o["order"]["type"] == "disband" && !o["submitted"] }

      expect(implied.size).to eq(1)
      expect(game.open_phase.position.units.map { |u| u.location.province.to_s }).not_to include(implied.first["order"]["at"])
      expect(game.open_phase.position.units.size).to eq(1)
    end

    it "opens no adjustment phase when no power has anything to do, and says so on the spring phase (AC-1.6)" do
      reveal_position!(game, units: [ %i[france army par] ], orders: [], season: "fall", phase: "retreat", ownership: { par: :france })

      expect(next_titles).to eq([ "Fall 1901 · Retreat", "Spring 1902 · Movement" ])
      expect(game.adjustment_skipped?).to be(true)
    end

    it "keeps saying so when the host edits the date of that spring phase, and not after an adjustment phase (AC-1.9)" do
      reveal_position!(game, units: [ %i[france army par] ], orders: [], season: "fall", phase: "retreat", ownership: { par: :france })
      game.edit_position!(2, { "action" => "date_set", "from_season" => "spring", "from_year" => 1902, "to_season" => "spring", "to_year" => 1903 })
      expect(game.adjustment_skipped?).to be(true)

      other = Game.start!(host: host_account, power: "germany").game
      reveal_position!(other, units: [ %i[france army par], %i[france army mar] ], orders: [], season: "fall", phase: "adjustment", ownership: { par: :france })
      expect(other.adjustment_skipped?).to be(false)
    end

    describe "a solo victory" do
      it "stores the adjudication and opens no phase when a power ends a fall with the map's threshold (AC-7.1)" do
        revealed = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: farm)

        expect(revealed.adjudication).to be_present
        expect(game.phases.count).to eq(1)
        expect([ game.over?, game.open_phase ]).to eq([ true, nil ])
        expect(game.victory.power).to eq("germany")
      end

      it "sends no seat-status message after the winning reveal" do
        reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: farm)

        expect(ActionCable.server.pubsub.broadcasts("seat_status:#{game.public_id}")).to be_empty
      end

      it "opens the next phase when a spring phase finds a power at the threshold, and shows no winner (AC-7.4)" do
        reveal_position!(game, units: [], orders: [], ownership: farm)

        expect([ game.over?, game.open_phase.title, game.victory ]).to eq([ false, "Fall 1901 · Movement", nil ])
      end

      it "opens the spring phase when an adjustment phase finds a power at the threshold (AC-7.4)" do
        reveal_position!(game, units: [], orders: [], season: "fall", phase: "adjustment", ownership: farm)

        expect([ game.over?, game.open_phase.title, game.victory ]).to eq([ false, "Spring 1902 · Movement", nil ])
      end

      it "opens the next phase when the leader has one center fewer than the threshold at the end of a fall (AC-7.7)" do
        reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: farm.first(RulesEngine.victory_centers - 1).to_h)

        expect(game.over?).to be(false)
        expect(game.open_phase.title).to eq("Fall 1901 · Adjustment")
      end
    end
  end
end
