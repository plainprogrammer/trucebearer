require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe OrderChoices do
  include RulesHelpers

  def positions
    {
      "the starting position" => RulesEngine.starting_position,
      "fleets at sea, armies on the coast, a split coast" => rules_position(units: [
        [ :france, :fleet, :mao ], [ :france, :fleet, :gol ], [ :france, :army, :gas ], [ :france, :army, :mar ], [ :england, :fleet, :eng ] ]),
      "an army with a land route and a convoy chain" => rules_position(units: [
        [ :england, :army, :lon ], [ :england, :fleet, :nth ], [ :germany, :fleet, :hel ] ]),
      "a support to move only (VIE for WAR is not adjacent)" => rules_position(units: [
        [ :austria, :army, :vie ], [ :russia, :army, :war ], [ :austria, :army, :bud ] ]),
      "a support to hold only (a fleet in ION, an army in TUN)" => rules_position(units: [ [ :italy, :fleet, :ion ], [ :italy, :army, :tun ] ])
    }
  end

  # Every save a chain of picks can reach, found by following each step's own choices.
  def saves_reachable(choices, draft = {})
    step = choices.step(draft)
    raise "no step for #{draft.inspect}" unless step

    step.choices.flat_map { |choice| choice.save ? [ choice.save ] : saves_reachable(choices, choice.draft) }
  end

  it "reaches exactly the legal orders of every unit, none missing, none extra, none twice" do
    positions.each do |name, position|
      position.units.each do |unit|
        choices = OrderChoices.new(position, unit, ordered: true)
        legal = RulesEngine.legal_orders(position, unit).map { |order| JSON.generate(order.to_h) }

        expect(saves_reachable(choices).reject(&:empty?)).to match_array(legal), "#{name}: #{unit.type} in #{unit.location.province}"
      end
    end
  end

  it "offers Hold always, a kind only when the unit has such a legal order, and No order only when ordered" do
    start = RulesEngine.starting_position
    army = start.units.find { |u| u.location.province == :lvp }
    words = ->(ordered) { OrderChoices.new(start, army, ordered: ordered).step({}).choices.map(&:words) }

    expect(words.(false)).to eq([ "Hold", "Move", "Support" ])
    expect(words.(true)).to eq([ "Hold", "Move", "Support", "No order (holds)" ])
    expect(OrderChoices.new(start, army, ordered: true).step({}).choices.last.save).to eq("")
  end

  def unit_in(position, province) = position.units.find { |u| u.location.province == province.to_sym }

  def choices_for(position, province, ordered: false) = OrderChoices.new(position, unit_in(position, province), ordered: ordered)

  def legal_hashes(position, province) = RulesEngine.legal_orders(position, unit_in(position, province)).map(&:to_h)

  let(:start) { RulesEngine.starting_position }
  let(:sea) { rules_position(units: [ [ :france, :fleet, :mao ], [ :france, :fleet, :gol ] ]) }
  let(:ln) { rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]) }

  it "lists each destination once, in the gem's order, and saves a destination that has one order" do
    step = choices_for(start, :lon).step("kind" => "move")
    expected = legal_hashes(start, :lon).select { |h| h["type"] == "move" }.map { |h| h["destination"]["province"] }.uniq

    expect(step.title).to eq("Move where?")
    expect(step.choices.map(&:province)).to eq(expected)
    expect(step.choices).to all(satisfy { |choice| choice.save && choice.draft.nil? })
  end

  it "links a split-coast destination to its coast step, which lists the coasts the gem offered" do
    spain = choices_for(sea, :mao).step("kind" => "move").choices.find { |c| c.province == "spa" }
    expect(spain.draft).to eq("kind" => "move", "to" => "spa")
    expect(spain.save).to be_nil

    coast = choices_for(sea, :mao).step(spain.draft)
    expect(coast.title).to eq("Which coast?")
    expect(coast.choices.map(&:words)).to eq([ "North coast (NC)", "South coast (SC)" ])
    expect(coast.choices.map { |c| JSON.parse(c.save)["destination"]["coast"] }).to eq(%w[nc sc])
  end

  it "notes the coast on a destination with one reachable coast, and saves from the row" do
    spain = choices_for(sea, :gol).step("kind" => "move").choices.find { |c| c.province == "spa" }

    expect(spain.note).to eq("south coast")
    expect(JSON.parse(spain.save)["destination"]["coast"]).to eq("sc")
    expect(spain.draft).to be_nil
  end

  it "links a destination with a plain and a convoy move to 'By land' and 'By convoy'" do
    yorkshire = choices_for(ln, :lon).step("kind" => "move").choices.find { |c| c.province == "yor" }
    expect(yorkshire.draft).to eq("kind" => "move", "to" => "yor")

    how = choices_for(ln, :lon).step(yorkshire.draft)
    expect(how.title).to eq("How does it get there?")
    expect(how.choices.map(&:words)).to eq([ "By land", "By convoy" ])
    expect(how.choices.map { |c| JSON.parse(c.save)["type"] }).to eq(%w[move move_via_convoy])
  end

  it "marks an army's convoy-only destination 'needs a convoy' and saves the plain move" do
    norway = choices_for(ln, :lon).step("kind" => "move").choices.find { |c| c.province == "nwy" }

    expect(norway.note).to eq("needs a convoy")
    expect(JSON.parse(norway.save)).to include("type" => "move", "at" => "lon")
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

  it "gives nil for a draft that names no legal choice: unknown kind or key, a kind with no orders, a bad target or destination, a complete draft, a non-String" do
    choices = choices_for(start, :lvp)
    [ { "kind" => "teleport" }, { "kind" => "move", "to" => "xyz" }, { "kind" => "support", "target" => "zzz" },
      { "kind" => "convoy" }, { "bad" => "1" }, { "kind" => 1 }, { "to" => "cly" }, { "kind" => "move", "to" => "cly" } ].each do |draft|
      expect(choices.step(draft)).to be_nil, draft.inspect
    end
  end

  it "gives the trail and the back draft of each step: nil for step 1, {} for a kind alone, the kind's draft for the second step" do
    choices = choices_for(start, :lvp)
    expect(choices.step({}).back).to be_nil
    expect(choices.step("kind" => "move").back).to eq({})
    expect(choices.step("kind" => "move").trail.map(&:words)).to eq([ "Move" ])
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

    it "offers Retreat when the unit has an option, Disband, and No order (disbands) only when an order is saved" do
      step = retreat_choices("vie").step({})
      expect(step.title).to eq("What should it do?")
      expect(step.choices.map(&:words)).to eq([ "Retreat", "Disband" ])
      expect(step.choices.first.draft).to eq("kind" => "retreat")
      expect(JSON.parse(step.choices.last.save)).to include("type" => "disband", "at" => "vie")
      expect(retreat_choices("vie", ordered: true).step({}).choices.map(&:words)).to eq([ "Retreat", "Disband", "No order (disbands)" ])
      expect(retreat_choices("vie", ordered: true).step({}).choices.last.save).to eq("")
    end

    it "leaves Retreat out for a unit whose only legal order is the disband" do
      boxed = rules_position(units: [ [ :germany, :army, :boh ], [ :germany, :army, :gal ], [ :germany, :army, :tyr ], [ :germany, :army, :tri ], [ :germany, :army, :bud ] ],
                             phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ])
      expect(retreat_choices("vie", position: boxed).step({}).choices.map(&:words)).to eq([ "Disband" ])
    end

    it "lists the destinations the gem names for that unit and no others, each saving a retreat" do
      step = retreat_choices("vie").step("kind" => "retreat")
      expected = RulesEngine.legal_orders(retreat, dislodged_unit(retreat, :vie)).map(&:to_h).select { |h| h["type"] == "retreat" }.map { |h| h["destination"]["province"] }

      expect(step.title).to eq("Retreat where?")
      expect(step.trail.map(&:words)).to eq([ "Retreat" ])
      expect(step.back).to eq({})
      expect(step.choices.map(&:province)).to eq(expected)
      expect(step.choices.map { |c| JSON.parse(c.save)["type"] }.uniq).to eq([ "retreat" ])
    end

    it "links a split-coast destination to a Which coast? step and names the coast of a single-coast one" do
      mao = retreat_choices("mao").step("kind" => "retreat")
      spain = mao.choices.find { |c| c.province == "spa" }
      expect(spain.draft).to eq("kind" => "retreat", "to" => "spa")
      expect(spain.save).to be_nil

      coast = retreat_choices("mao").step(spain.draft)
      expect(coast.title).to eq("Which coast?")
      expect(coast.trail.map { |t| [ t.words, t.province ] }).to eq([ [ "Retreat to", "spa" ] ])
      expect(coast.back).to eq("kind" => "retreat")
      expect(coast.choices.map(&:words)).to eq([ "North coast (NC)", "South coast (SC)" ])

      gol = retreat_choices("gol").step("kind" => "retreat").choices.find { |c| c.province == "spa" }
      expect(gol.note).to eq("south coast")
    end

    it "gives nil for a draft that is not a legal choice of a retreat" do
      choices = retreat_choices("vie")
      [ { "kind" => "move" }, { "kind" => "retreat", "to" => "xyz" }, { "kind" => "retreat", "to" => "bud" }, { "kind" => "support" },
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
