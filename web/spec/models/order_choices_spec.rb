require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe OrderChoices do
  include RulesHelpers

  # Each position with the "by convoy" moves its screens leave out, as [from, to]: the ones only the army's own power's
  # fleets could carry (docs/behavior/orders.md, "Order pickers").
  def positions
    {
      "the starting position" => [ RulesEngine.starting_position, [] ],
      "fleets at sea, armies on the coast, a split coast" => [ rules_position(units: [
        [ :france, :fleet, :mao ], [ :france, :fleet, :gol ], [ :france, :army, :gas ], [ :france, :army, :mar ], [ :england, :fleet, :eng ] ]),
        [ %w[gas bre], %w[gas spa], %w[mar pie], %w[mar spa] ] ],
      "a sea route of the seat's own fleet" => [ rules_position(units: [
        [ :england, :army, :lon ], [ :england, :fleet, :nth ], [ :germany, :fleet, :hel ] ]), [ %w[lon yor] ] ],
      "a sea route of another power's fleet" => [ rules_position(units: [ [ :england, :army, :lon ], [ :france, :fleet, :nth ] ]), [] ],
      "a sea route that mixes the two" => [ rules_position(units: [
        [ :england, :army, :yor ], [ :england, :fleet, :nth ], [ :france, :fleet, :eng ] ]), [ %w[yor edi], %w[yor lon], %w[yor wal] ] ],
      "a support to move only (VIE for WAR is not adjacent)" => [ rules_position(units: [
        [ :austria, :army, :vie ], [ :russia, :army, :war ], [ :austria, :army, :bud ] ]), [] ],
      "a support to hold only (a fleet in ION, an army in TUN)" => [ rules_position(units: [ [ :italy, :fleet, :ion ], [ :italy, :army, :tun ] ]), [] ]
    }
  end

  describe "the first screen" do
    def first_step(units, province, **rest)
      position = rules_position(units: units, **rest)
      unit = (position.units + position.dislodged_units.map(&:unit)).find { |u| u.location.province.to_s == province }
      OrderChoices.new(position, unit, ordered: false).step({})
    end

    def rows_to(step, province) = step.parts.flat_map(&:choices).select { |c| c.province == province }

    it "offers 'by convoy' only where other powers' fleets could carry the army by themselves" do
      own = first_step([ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ], "lon")
      foreign = first_step([ [ :england, :army, :lon ], [ :france, :fleet, :nth ] ], "lon")
      mixed = first_step([ [ :england, :army, :yor ], [ :england, :fleet, :nth ], [ :france, :fleet, :eng ] ], "yor")

      expect(rows_to(own, "yor").map(&:suffix)).to eq([ nil ])
      expect(rows_to(foreign, "yor").map { |c| [ c.suffix, c.note ] }).to eq([ [ nil, nil ], [ "by convoy", "another power's fleet" ] ])
      expect(rows_to(foreign, "yor").map { |c| JSON.parse(c.save)["type"] }).to eq(%w[move move_via_convoy])
      expect(rows_to(mixed, "wal").map(&:suffix)).to eq([ nil ])
    end

    it "lists places only a convoy can reach under their own heading" do
      step = first_step([ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ], "lon")

      expect(step.parts.map(&:heading)).to eq([ "Move to", "Needs a convoy" ])
      expect(step.parts.first.choices.map(&:province)).to match_array(%w[wal yor])
      expect(step.parts.last.choices.map(&:province)).to include("nwy")
      expect(step.parts.flat_map(&:choices).map(&:note)).to all(be_nil)
    end

    it "lists each reachable coast as its own row" do
      step = first_step([ [ :france, :fleet, :mao ] ], "mao")

      expect(rows_to(step, "spa").map(&:coast)).to eq(%w[nc sc])
      expect(rows_to(step, "spa").map { |c| JSON.parse(c.save)["destination"]["coast"] }).to eq(%w[nc sc])
    end

    it "keeps a retreat's Disband apart from its places" do
      step = first_step([ [ :germany, :army, :ser ] ], "vie", phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ])

      expect(step.actions.map(&:words)).to eq([ "Disband" ])
      expect(step.parts.map(&:heading)).to eq([ "Retreat to" ])
    end
  end

  # Every save a chain of picks can reach, found by following each step's own choices.
  def saves_reachable(choices, draft = {})
    step = choices.step(draft)
    raise "no step for #{draft.inspect}" unless step

    step.choices.flat_map { |choice| choice.save ? [ choice.save ] : saves_reachable(choices, choice.draft) }
  end

  it "reaches exactly the legal orders of every unit, less the 'by convoy' ones left out, none extra, none twice" do
    positions.each do |name, (position, left_out)|
      omitted = []
      position.units.each do |unit|
        province = unit.location.province.to_s
        legal = RulesEngine.legal_orders(position, unit).map { |order| JSON.generate(order.to_h) }
        reached = saves_reachable(OrderChoices.new(position, unit, ordered: true)).reject(&:empty?)

        expect(reached - legal).to be_empty, "#{name}: #{unit.type} in #{province}"
        expect(reached.uniq.size).to eq(reached.size), "#{name}: #{unit.type} in #{province}"
        omitted += (legal - reached).map { |json| JSON.parse(json) }.map { |h| h["type"] == "move_via_convoy" ? [ h["at"], h["to"] ] : h }
      end
      expect(omitted).to match_array(left_out), name
    end
  end

  def unit_in(position, province) = position.units.find { |u| u.location.province == province.to_sym }

  def choices_for(position, province, ordered: false) = OrderChoices.new(position, unit_in(position, province), ordered: ordered)

  def legal_hashes(position, province) = RulesEngine.legal_orders(position, unit_in(position, province)).map(&:to_h)

  let(:start) { RulesEngine.starting_position }
  let(:sea) { rules_position(units: [ [ :france, :fleet, :mao ], [ :france, :fleet, :gol ] ]) }
  let(:ln) { rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]) }
  let(:foreign) { rules_position(units: [ [ :england, :army, :lon ], [ :france, :fleet, :nth ] ]) }

  it "offers Hold always, Support and Convoy only with such a legal order, and No order apart only when ordered" do
    step = ->(position, province, ordered: false) { choices_for(position, province, ordered: ordered).step({}) }

    expect(step.(start, :lvp).actions.map(&:words)).to eq([ "Hold", "Support" ])
    expect(step.(ln, :nth).actions.map(&:words)).to eq([ "Hold", "Support", "Convoy" ])
    expect(step.(rules_position(units: [ [ :france, :fleet, :mao ] ]), :mao).actions.map(&:words)).to eq([ "Hold" ])
    expect(step.(start, :lvp).undo).to be_nil
    expect(step.(start, :lvp, ordered: true).undo.to_h).to include(words: "No order (holds)", save: "")
  end

  it "heads the first screen 'What should it do?' with no trail and nowhere back but the order screen" do
    step = choices_for(start, :lvp).step({})

    expect([ step.title, step.trail, step.back ]).to eq([ "What should it do?", [], nil ])
  end

  it "keeps a province's rows together, the plain move first, in the gem's order" do
    rows = choices_for(foreign, :lon).step({}).parts.first.choices.map { |c| [ c.province, JSON.parse(c.save)["type"] ] }
    legal = legal_hashes(foreign, :lon).select { |h| %w[move move_via_convoy].include?(h["type"]) }
    walkable = legal.map { |h| [ h["type"] == "move_via_convoy" ? h["to"] : h["destination"]["province"], h["type"] ] }
                    .select { |province, _| RulesEngine.army_adjacent?("lon", province) }

    expect(rows.map(&:first)).to eq(walkable.map(&:first).uniq.flat_map { |province| walkable.select { |p, _| p == province }.map(&:first) })
    expect(rows).to include([ "yor", "move" ], [ "yor", "move_via_convoy" ])
    expect(rows.index([ "yor", "move_via_convoy" ])).to eq(rows.index([ "yor", "move" ]) + 1)
  end

  it "asks for an army's legal orders a second time only when it has a 'by convoy' move" do
    calls = 0
    allow(RulesEngine).to receive(:legal_orders).and_wrap_original { |original, *args| original.call(*args).tap { calls += 1 } }

    expect { choices_for(foreign, :lon).step({}) }.to change { calls }.by(2)
    expect { choices_for(start, :lvp).step({}) }.to change { calls }.by(1)
  end

  it "draws no empty part" do
    expect(choices_for(start, :lvp).step({}).parts.map(&:heading)).to eq([ "Move to" ])
  end

  it "names one reachable coast on its row, and saves the move to it" do
    rows = choices_for(sea, :gol).step({}).parts.first.choices.select { |c| c.province == "spa" }

    expect(rows.map(&:coast)).to eq([ "sc" ])
    expect(JSON.parse(rows.first.save)["destination"]["coast"]).to eq("sc")
    expect(rows.first.draft).to be_nil
  end

  it "lists the supported units once, then 'Hold in place' first, then each destination" do
    list = choices_for(start, :lvp).step("kind" => "support")
    edinburgh = list.choices.find { |c| c.province == "edi" }
    expect(list.choices.map(&:province)).to eq(list.choices.map(&:province).uniq)
    expect([ edinburgh.words, edinburgh.note ]).to eq([ "Fleet in", "England" ])

    how = choices_for(start, :lvp).step(edinburgh.draft)
    moves = legal_hashes(start, :lvp).select { |h| h["type"] == "support_move" && h["from"] == "edi" }.map { |h| h["to"] }
    expect(how.title).to eq("Support it how?")
    expect(how.choices.map(&:words)).to eq([ "Hold in place" ] + [ "Move to" ] * moves.size)
    expect(how.choices.drop(1).map(&:province)).to eq(moves)
  end

  it "lists the convoyable armies once, then their destinations" do
    armies = choices_for(ln, :nth).step("kind" => "convoy")
    london = armies.choices.first
    expect(armies.choices.map(&:province)).to eq([ "lon" ])
    expect([ london.words, london.note ]).to eq([ "Army in", "England" ])

    where = choices_for(ln, :nth).step(london.draft)
    expected = legal_hashes(ln, :nth).select { |h| h["type"] == "convoy" && h["from"] == "lon" }.map { |h| h["to"] }
    expect(where.title).to eq("Convoy it where?")
    expect(where.choices.map(&:province)).to eq(expected)
  end

  it "gives nil for a draft that names no legal choice: an old or unknown kind or key, a kind with no orders, a bad target, a complete draft, a non-String" do
    choices = choices_for(start, :lvp)
    [ { "kind" => "teleport" }, { "kind" => "move" }, { "kind" => "move", "to" => "cly" }, { "kind" => "retreat" },
      { "kind" => "support", "target" => "zzz" }, { "kind" => "support", "to" => "cly" }, { "kind" => "convoy" },
      { "bad" => "1" }, { "kind" => 1 }, { "to" => "cly" } ].each do |draft|
      expect(choices.step(draft)).to be_nil, draft.inspect
    end
  end

  it "gives the trail and the back draft of each later step: {} for a kind alone, the kind's draft for the second step" do
    choices = choices_for(start, :lvp)
    expect(choices.step("kind" => "support").back).to eq({})
    expect(choices.step("kind" => "support").trail.map(&:words)).to eq([ "Support" ])
    how = choices.step("kind" => "support", "target" => "edi")
    expect(how.back).to eq("kind" => "support")
    expect(how.trail.map { |t| [ t.words, t.province ] }).to eq([ [ "Support", nil ], [ "Fleet in", "edi" ] ])
  end

  # A dislodged unit's picker. The retreat orders are the gem's own legal orders; the disband comes first.
  describe "for a dislodged unit" do
    let(:retreat) do
      rules_position(units: [ [ :germany, :army, :ser ], [ :germany, :army, :tyr ] ], phase: "retreat",
                     dislodged: [ [ :austria, :army, :vie, :boh ], [ :italy, :fleet, :gol, :tys ], [ :france, :fleet, :mao, :bre ] ])
    end

    def dislodged_unit(position, province) = position.dislodged_units.map(&:unit).find { |u| u.location.province == province.to_sym }

    def retreat_choices(province, ordered: false, position: retreat) = OrderChoices.new(position, dislodged_unit(position, province), ordered: ordered)

    def retreat_legal(province) = RulesEngine.legal_orders(retreat, dislodged_unit(retreat, province)).map { |order| JSON.generate(order.to_h) }

    it "reaches exactly the gem's legal orders of every dislodged unit, none missing, none extra, none twice" do
      %w[vie gol mao].each do |province|
        expect(saves_reachable(retreat_choices(province, ordered: true)).reject(&:empty?)).to match_array(retreat_legal(province)), province
      end
    end

    it "offers Disband above the places, and No order (disbands) only when an order is saved" do
      step = retreat_choices("vie").step({})
      expect([ step.title, step.trail, step.back ]).to eq([ "What should it do?", [], nil ])
      expect(step.actions.map(&:words)).to eq([ "Disband" ])
      expect(JSON.parse(step.actions.first.save)).to include("type" => "disband", "at" => "vie")
      expect(step.undo).to be_nil
      expect(retreat_choices("vie", ordered: true).step({}).undo.to_h).to include(words: "No order (disbands)", save: "")
    end

    it "lists no places for a unit whose only legal order is the disband" do
      boxed = rules_position(units: [ [ :germany, :army, :boh ], [ :germany, :army, :gal ], [ :germany, :army, :tyr ], [ :germany, :army, :tri ], [ :germany, :army, :bud ] ],
                             phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ])
      expect(retreat_choices("vie", position: boxed).step({}).parts).to eq([])
    end

    it "lists the destinations the gem names for that unit and no others, each saving a retreat" do
      part = retreat_choices("vie").step({}).parts.first
      expected = RulesEngine.legal_orders(retreat, dislodged_unit(retreat, :vie)).map(&:to_h).select { |h| h["type"] == "retreat" }.map { |h| h["destination"]["province"] }

      expect(part.heading).to eq("Retreat to")
      expect(part.choices.map(&:province)).to eq(expected)
      expect(part.choices.map { |c| JSON.parse(c.save)["type"] }.uniq).to eq([ "retreat" ])
    end

    it "lists each coast of a split-coast destination on its own row, and names the coast of a single-coast one" do
      spain = ->(province) { retreat_choices(province).step({}).parts.first.choices.select { |c| c.province == "spa" } }

      expect(spain.("mao").map(&:coast)).to eq(%w[nc sc])
      expect(spain.("gol").map(&:coast)).to eq([ "sc" ])
    end

    it "gives nil for any draft" do
      choices = retreat_choices("vie")
      [ { "kind" => "move" }, { "kind" => "retreat" }, { "kind" => "retreat", "to" => "bud" }, { "kind" => "support" },
        { "bad" => "1" }, { "kind" => 1 } ].each do |draft|
        expect(choices.step(draft)).to be_nil, draft.inspect
      end
    end
  end

  # A unit of a power with a disband due has one step, "Disband".
  describe "a unit in an adjustment phase" do
    let(:adjustment) do
      rules_position(units: [ [ :france, :army, :par ], [ :france, :fleet, :bre ] ], ownership: { par: :france }, phase: "adjustment", season: "fall")
    end

    def disband_choices(province, ordered: false)
      OrderChoices.new(adjustment, adjustment.units.find { |u| u.location.province.to_s == province }, ordered: ordered)
    end

    it "offers Disband, saving the unit's disband, and nothing else" do
      step = disband_choices("par").step({})

      expect(step.choices.map(&:words)).to eq([ "Disband" ])
      expect(step.choices.map(&:save)).to eq([ json_of(rules_order(:disband, :france, :par)) ])
      expect(step.choices.map(&:draft)).to all(be_nil)
      expect(step.back).to be_nil
    end

    it "offers No disband (keeps it) as well, saving a blank, only when a disband is saved" do
      step = disband_choices("bre", ordered: true).step({})

      expect(step.choices.map(&:words)).to eq([ "Disband", "No disband (keeps it)" ])
      expect(step.choices.last.save).to eq("")
    end

    it "gives nil for any draft, in a unit of either type" do
      %w[par bre].each do |province|
        [ { "kind" => "move" }, { "kind" => "retreat" }, { "bad" => "1" } ].each do |draft|
          expect(disband_choices(province).step(draft)).to be_nil, "#{province} #{draft.inspect}"
        end
      end
    end

    it "reaches exactly the unit's legal orders" do
      %w[par bre].each do |province|
        unit = adjustment.units.find { |u| u.location.province.to_s == province }
        legal = RulesEngine.legal_orders(adjustment, unit).map { |order| JSON.generate(order.to_h) }

        expect(saves_reachable(disband_choices(province, ordered: true)).reject(&:empty?)).to match_array(legal)
      end
    end
  end

  # The coast goes to the view beside the province, which words it (docs/behavior/orders.md, "Order pickers").
  describe "a supported unit's coast" do
    %w[nc sc].each do |coast|
      it "gives a supported fleet on Spain's #{coast} its coast, on the choice and on the trail" do
        position = rules_position(units: [ [ :france, :army, :mar ], [ :france, :fleet, :spa, coast ] ])
        choices = choices_for(position, :mar)

        fleet = choices.step("kind" => "support").choices.find { |choice| choice.province == "spa" }
        how = choices.step("kind" => "support", "target" => "spa")

        expect([ fleet.words, fleet.coast ]).to eq([ "Fleet in", coast ])
        expect(how.trail.last.to_h).to eq(words: "Fleet in", province: "spa", coast: coast)
      end
    end

    it "gives an army on Spain no coast, supported or convoyed" do
      position = rules_position(units: [ [ :france, :army, :mar ], [ :france, :army, :spa ], [ :france, :fleet, :mao ] ])

      supported = choices_for(position, :mar).step("kind" => "support").choices.find { |choice| choice.province == "spa" }
      convoyed = choices_for(position, :mao).step("kind" => "convoy").choices.find { |choice| choice.province == "spa" }
      trails = [ choices_for(position, :mar).step("kind" => "support", "target" => "spa"),
                 choices_for(position, :mao).step("kind" => "convoy", "target" => "spa") ].map { |step| step.trail.last.coast }

      expect([ supported.coast, convoyed.coast, *trails ]).to all(be_nil)
    end
  end
end
