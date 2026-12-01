require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 029: RulesEngine.adjudicate and load_adjudication answer with the gem. It replaces the stand-in's spec.
RSpec.describe "RulesEngine.adjudicate and load_adjudication" do
  include RulesHelpers

  let(:start) { RulesEngine.starting_position }
  let(:result) { RulesEngine.adjudicate(start, [ move(:england, :lon, :nth) ]) }

  it "has no stand_in? any more (AC-3.2)" do
    expect(RulesEngine).not_to respond_to(:stand_in?)
  end

  describe "load_adjudication (AC-2.3)" do
    it "returns an object as it is, builds one from its hash form, and passes nil" do
      expect(RulesEngine.load_adjudication(result)).to equal(result)
      expect(RulesEngine.load_adjudication(result.to_h)).to eq(result)
      expect(RulesEngine.load_adjudication(nil)).to be_nil
    end

    it "raises InvalidInput for what the gem refuses" do
      good = result.to_h
      void = RulesEngine.adjudicate(start, [ rules_order(:hold, :france, :lon) ]).to_h # England's London: a void order
      void["outcomes"].first["dislodged"] = true # a void order can't be dislodged: an impossible object
      # Each bad value is paired with a word its message must carry, so the error is the one meant (the gem names the key or value).
      bad = { good.merge("format" => 2) => /format 2/, good.except("format") => /"format"/, good.merge("extra" => 1) => /"extra"/,
              good.except("paradox") => /"paradox"/, good.merge("outcomes" => [ good["outcomes"].first.merge("result" => "bogus") ]) => /bogus/,
              void => /void order cannot be dislodged/, 42 => /got 42/, "x" => /got "x"/, [] => /got \[\]/ }
      bad.each do |value, message|
        expect { RulesEngine.load_adjudication(value) }.to raise_error(RulesEngine::InvalidInput, message), value.inspect[0, 60]
      end
    end
  end

  it "loads a paradox result, a retreat result and an adjustment result, and refuses an ignored outcome in a movement result (spec 045 AC-2.4)" do
    to = ->(at, province) { rules_order(:retreat, :austria, at, destination: { "province" => province.to_s, "coast" => nil }) }
    retreat_position = rules_position(units: [ %i[turkey army ser], %i[italy army gre], %i[russia army vie], %i[germany army tyr] ], phase: "retreat",
                                      dislodged: [ %i[austria army ser bul], %i[austria army gre bul], %i[austria army vie gal], %i[italy army tyr mun] ])
    retreat = RulesEngine.adjudicate(retreat_position, [ to.(:ser, :alb), to.(:gre, :alb), to.(:vie, :boh) ]) # two bounce, one succeeds, one is disbanded
    england = rules_position(units: [ %i[england fleet nth] ], ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
    build = ->(at) { rules_order(:build, :england, at, unit_type: "army", coast: nil) }
    adjustment = RulesEngine.adjudicate(england, [ build.(:lon), build.(:lon) ])
    paradox_position = rules_position(units: [ %i[england fleet lon], %i[england fleet wal], %i[france army bre], %i[france fleet eng] ]) # DATC 6.F.14
    paradox = RulesEngine.adjudicate(paradox_position, [ rules_order(:support_move, :england, :lon, from: "wal", to: "eng"), move(:england, :wal, :eng),
                                                         move(:france, :bre, :lon), rules_order(:convoy, :france, :eng, from: "bre", to: "lon") ])
    expect(paradox.paradox).to be(true)
    expect(retreat.outcomes.map(&:result)).to eq(%i[bounced bounced succeeded disbanded])
    [ retreat, adjustment, paradox ].each { |adjudication| expect(RulesEngine.load_adjudication(adjudication.to_h)).to eq(adjudication) }

    # A rule only 0.3.0 has: :ignored belongs to an adjustment result (a movement result may not hold it, whatever the order).
    stray = result.to_h
    stray["outcomes"].insert(1, { "order" => { "format" => 1, "type" => "disband", "power" => "england", "at" => "edi" }, "result" => "ignored",
                                  "submitted" => true, "dislodged" => false })
    expect { RulesEngine.load_adjudication(stray) }.to raise_error(RulesEngine::InvalidInput, /adjustment phase/)
  end

  describe "adjudicate (AC-2.4, AC-2.5)" do
    it "gives the documented result for a legal move" do
      expect(result.outcomes.first.result).to eq(:succeeded)
      expect(result.paradox).to be(false)
      expect(result.position.phase).to eq(:retreat)
    end

    it "raises InvalidInput for an argument of the wrong class, or two orders for one province, and nothing for a position's phase (spec 045 AC-2.1)" do
      expect { RulesEngine.adjudicate(nil, []) }.to raise_error(RulesEngine::InvalidInput)
      expect { RulesEngine.adjudicate(start, nil) }.to raise_error(RulesEngine::InvalidInput)
      twice = [ rules_order(:hold, :england, :lon), move(:england, :lon, :nth) ]
      expect { RulesEngine.adjudicate(start, twice) }.to raise_error(RulesEngine::InvalidInput)
    end

    it "resolves a retreat position and an adjustment position, with no orders, instead of raising (spec 045 AC-2.1)" do
      retreat = rules_position(units: [ %i[turkey army ser] ], phase: "retreat", dislodged: [ %i[austria army ser bul] ])
      result = RulesEngine.adjudicate(retreat, [])
      expect(result.position.phase).to eq(:retreat)
      expect(result.outcomes.map { |o| [ o.result, o.submitted ] }).to eq([ [ :disbanded, false ] ])

      adjustment = rules_position(units: [ %i[france army par], %i[france army mar] ], season: "fall", phase: "adjustment")
      adjudicated = RulesEngine.adjudicate(adjustment, [])
      expect(adjudicated.position.phase).to eq(:adjustment)
      expect(adjudicated.outcomes.map(&:result)).to eq(%i[disbanded disbanded])
    end

    it "bounces both armies of a swap with no convoy (the stand-in let both succeed)" do
      swap = [ move(:austria, :vie, :bud), move(:austria, :bud, :vie) ]
      expect(RulesEngine.adjudicate(start, swap).outcomes.first(2).map(&:result)).to eq(%i[bounced bounced])
    end

    it "reports a support for a unit that moves, and a support for a move nobody makes, as unmatched" do
      orders = [ move(:austria, :bud, :ser), rules_order(:support_hold, :austria, :vie, target: "bud") ]
      expect(RulesEngine.adjudicate(start, orders).outcomes.map(&:result).first(2)).to eq(%i[succeeded unmatched])
      nobody = [ rules_order(:support_move, :austria, :vie, from: "bud", to: "gal") ]
      expect(RulesEngine.adjudicate(start, nobody).outcomes.first.result).to eq(:unmatched)
    end
  end
end
