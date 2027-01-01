require "rails_helper"
require_relative "../support/rules_helpers"

# The pickers offer an army's move "by convoy" only where other powers' fleets could carry it by themselves
# (docs/behavior/orders.md, "Order pickers"). That leaves no order out as long as every hidden one does what the plain
# move does, or has no route. This adjudicates both over positions and other units' orders made from a fixed seed, so a
# gem upgrade that changes how a convoy is routed fails here.
RSpec.describe "The moves by convoy that the pickers leave out" do
  include RulesHelpers

  # Neighboring coast provinces, the chains of seas between them, and the places around them where other units can stand.
  # both_needed: no one sea of the chain joins the two provinces.
  def pairs
    [
      { ends: %i[yor wal], chains: [ %i[nth eng] ], both_needed: true, land: %i[lon lvp edi], seas: %i[iri hel ska nwg mao] },
      { ends: %i[rom apu], chains: [ %i[tys ion] ], both_needed: true, land: %i[ven nap tus], seas: %i[adr gol wes aeg] },
      { ends: %i[lon yor], chains: [ %i[nth], %i[eng nth] ], land: %i[wal lvp edi], seas: %i[iri hel nwg mao] },
      { ends: %i[lon wal], chains: [ %i[eng] ], land: %i[yor lvp], seas: %i[nth iri mao] },
      { ends: %i[hol kie], chains: [ %i[hel], %i[nth hel] ], land: %i[bel ruh ber den], seas: %i[eng ska bal] },
      { ends: %i[den swe], chains: [ %i[bal], %i[ska], %i[nth ska] ], land: %i[kie nwy fin], seas: %i[bot eng nwg] },
      { ends: %i[bel hol], chains: [ %i[nth], %i[eng nth] ], land: %i[pic bur ruh kie], seas: %i[hel ska iri] },
      { ends: %i[bre gas], chains: [ %i[mao], %i[eng mao] ], land: %i[pic par bur mar], seas: %i[iri wes nth] },
      { ends: %i[con smy], chains: [ %i[aeg], %i[aeg eas] ], land: %i[ank arm syr], seas: %i[bla ion] },
      { ends: %i[pie tus], chains: [ %i[gol] ], land: %i[ven mar tyr], seas: %i[tys wes adr] }
    ]
  end

  # A constant set in this block is a global one, so its name says whose it is.
  ConvoyProofCase = Data.define(:position, :from, :to, :others, :mixed)

  def others_powers = %i[france germany austria]

  def generate(random)
    pair = pairs.sample(random: random)
    from, to = pair[:ends].shuffle(random: random)
    chain = pair[:chains].sample(random: random)
    route = chain.to_h { |sea| [ sea, [ :england, :france, :france, nil ].sample(random: random) ] }.compact

    units = [ [ :england, :army, from ] ]
    units += route.map { |sea, power| [ power, :fleet, sea ] }
    units << [ [ *others_powers, :england ].sample(random: random), :army, to ] if random.rand < 0.6
    pair[:land].sample(random.rand(0..3), random: random).each { |p| units << [ others_powers.sample(random: random), :army, p ] }
    pair[:seas].sample(random.rand(0..2), random: random).each { |p| units << [ others_powers.sample(random: random), :fleet, p ] }

    position = rules_position(units: units)
    others = position.units.reject { |u| u.location.province == from }.map { |unit| pick(random, position, unit, from, to) }
    mixed = pair[:both_needed] && route.values.uniq.size == 2
    ConvoyProofCase.new(position, from.to_s, to.to_s, others, mixed)
  end

  # One unit's order, drawn from its legal ones: the matching convoy first, then those that touch the two provinces.
  def pick(random, position, unit, from, to)
    orders = RulesEngine.legal_orders(position, unit)
    matching = orders.find { |o| o.to_h.values_at("type", "from", "to") == [ "convoy", from.to_s, to.to_s ] }
    return matching if matching && random.rand < 0.75

    touching = orders.select { |o| touches?(o.to_h, [ from.to_s, to.to_s ]) }
    (touching.any? && random.rand < 0.75 ? touching : orders).sample(random: random)
  end

  def touches?(hash, provinces)
    [ hash.dig("destination", "province"), hash["target"], hash["from"], hash["to"] ].intersect?(provinces)
  end

  def screens_rule
    lambda do |position, army, to|
      OrderChoices.new(position, army, ordered: false).step({}).choices.any? { |c| c.suffix == "by convoy" && c.province == to }
    end
  end

  # Everything the two adjudications are compared on: the other orders' results, the army's result and whether it was
  # dislodged, the paradox flag and the next position.
  def told(adjudication, from)
    hash = adjudication.to_h
    army, others = hash["outcomes"].partition { |o| o["order"]["at"] == from }
    [ others, army.first.values_at("result", "dislodged"), hash["paradox"], hash["position"] ]
  end

  # One entry for each move "by convoy" that the rule does not offer: the case and what became of it.
  def hidden(offered)
    random = Random.new(398)
    400.times.flat_map do
      kase = generate(random)
      army = kase.position.units.find { |u| u.location.province.to_s == kase.from }
      orders = RulesEngine.legal_orders(kase.position, army)
      orders.select { |o| o.to_h["type"] == "move_via_convoy" }.reject { |o| offered.(kase.position, army, o.to_h["to"]) }.map do |by_convoy|
        to = by_convoy.to_h["to"]
        plain = orders.find { |o| o.to_h["type"] == "move" && o.to_h.dig("destination", "province") == to }
        convoyed = told(RulesEngine.adjudicate(kase.position, kase.others + [ by_convoy ]), kase.from)
        walked = told(RulesEngine.adjudicate(kase.position, kase.others + [ plain ]), kase.from)
        outcome = if convoyed == walked then :same
        elsif convoyed[1].first == "no_route" then :no_route
        else :different
        end
        [ kase, outcome ]
      end
    end
  end

  # Adjudicating every case takes a few seconds, so the screens' own rule runs once for the examples that read it.
  before(:context) { @by_screens = hidden(screens_rule) }

  it "never hides a by-convoy order that gives a different result" do
    different = @by_screens.select { |_, outcome| outcome == :different }

    expect(different.map { |kase, _| kase.to_h.merge(position: kase.position.to_h, others: kase.others.map(&:to_h)) }).to eq([])
  end

  it "covers what it claims to" do
    seen = @by_screens
    swaps = seen.count { |kase, _| kase.others.any? { |o| o.to_h["at"] == kase.to && o.to_h.dig("destination", "province") == kase.from } }
    support = seen.count { |kase, _| kase.others.any? { |o| o.to_h["type"] == "support_move" && o.to_h["to"] == kase.from } }

    expect(seen.map(&:last).tally.keys).to include(:same, :no_route)
    expect({ swaps: swaps, support_into_the_army: support, mixed_fleets: seen.count { |kase, _| kase.mixed } }.values).to all(be_positive)
  end

  # The control of the first example: a rule that offers nothing must be caught.
  it "reports a difference for a wrong rule" do
    expect(hidden(->(*) { false }).map(&:last)).to include(:different)
  end
end
