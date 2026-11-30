# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/datc"
require_relative "../../support/reference"
require_relative "../../support/random_convoy_boards"

# Szykman's rule for convoy paradoxes (docs/specs/039-convoy-paradoxes/spec.md): the fleets of
# the paradox loop are treated as holds, so their armies lose that route. The twelve DATC
# cases that pin the results are run in spec/datc/datc_adjudicate_spec.rb; this file tests
# the rule's own behavior on boards built from them.
RSpec.describe "TA.adjudicate: convoy paradoxes" do
  def kase(id) = Datc.load_all.find { |candidate| candidate.id == id }

  def run(case_or_pair)
    position, orders = case_or_pair.is_a?(Datc::Case) ? [case_or_pair.position, case_or_pair.entries.map(&:order)] : case_or_pair
    TA.adjudicate(position, orders)
  end

  def resolver_for(position, orders)
    entries = Reference.entries(position, orders)
    TA.const_get(:Resolver).new(position, entries.map(&:order))
  end

  def result_at(adjudication, province)
    adjudication.outcomes.find { |outcome| outcome.order.at == province }
  end

  def placed(units) = units.map { |unit| [unit.power, unit.type] }.tally

  it "sets the flag, turns the fleet into a hold and gives it :disrupted, dislodged or not (AC-2.1)" do
    survives = run(kase("6.F.16"))
    expect(survives.paradox).to be(true)
    expect([result_at(survives, :eng).result, result_at(survives, :eng).dislodged]).to eq([:disrupted, false])
    dislodged = run(kase("6.F.14"))
    expect([result_at(dislodged, :eng).result, result_at(dislodged, :eng).dislodged]).to eq([:disrupted, true])
  end

  it "keeps the convoy order of a fleet that carries a core move but that no move of the loop attacks (AC-2.2)" do
    result = run(kase("6.F.28"))
    expect(%i[nao bar].map { |province| result_at(result, province).result }).to eq(%i[given given])
    expect(%i[bot bal nth eng nwg mao].map { |province| result_at(result, province).result }).to all(eq(:disrupted))
  end

  it "resolves two separate loops in one adjudication (AC-2.3)" do
    result = run(kase("6.F.27"))
    expect([result_at(result, :nth).result, result_at(result, :nth).dislodged]).to eq([:disrupted, false])
    expect([result_at(result, :ion).result, result_at(result, :ion).dislodged]).to eq([:disrupted, true])
  end

  it "leaves a convoy that is not part of the loop alone (AC-1.5)" do
    result = run(kase("6.F.15"))
    expect(result_at(result, :naf).result).to eq(:succeeded)
    expect(%i[iri mao].map { |province| result_at(result, province).result }).to eq(%i[given given])
  end

  it "gives a paradox the same outcomes as when a disjoint region is adjudicated alone (AC-2.4)" do
    base = kase("6.F.14")
    far = [Board.unit(:austria, :army, "vie"), Board.unit(:austria, :army, "bud"), Board.unit(:russia, :army, "gal"),
           Board.unit(:turkey, :army, "bul")]
    far_orders = [O::Move.new(power: :austria, at: :vie, destination: L.new(province: :tri)),
                  O::SupportMove.new(power: :austria, at: :bud, from: :vie, to: :tri),
                  O::Move.new(power: :russia, at: :gal, destination: L.new(province: :bud)),
                  O::Hold.new(power: :turkey, at: :bul)]
    together = run([Board.position(*base.position.units, *far), base.entries.map(&:order) + far_orders])
    paradox_part = run(base)
    apart = run([Board.position(*far), far_orders])
    key = lambda do |adjudication, provinces|
      adjudication.outcomes.select { |o| provinces.include?(o.order.at) }.map { |o| [o.order, o.result, o.dislodged] }
    end
    paradox_provinces = base.position.units.map { |unit| unit.location.province }
    far_provinces = far.map { |unit| unit.location.province }
    expect(together.paradox).to be(true)
    after = together.position
    expect(placed(after.units + after.dislodged_units.map(&:unit))).to eq(placed(base.position.units + far))
    expect(key.call(together, paradox_provinces)).to eq(key.call(paradox_part, paradox_provinces))
    expect(key.call(together, far_provinces)).to eq(key.call(apart, far_provinces))
  end

  # The seeded boards never need a second round, so the choice of loops is tested on graphs built
  # by hand: a loop that waits, directly or through another decision, on another loop that holds a
  # route decision is left for a later round, and a loop with no route decision never blocks one.
  describe "which loops are the core (spec 039, \"Which fleets: the loop\")" do
    let(:resolver) { TA.const_get(:Resolver).allocate }
    let(:first_move) { [:move, :a] }
    let(:first_route) { [:route, :a] }
    let(:second_move) { [:move, :b] }
    let(:second_route) { [:route, :b] }
    let(:plain_one) { [:move, :c] }
    let(:plain_two) { [:move, :d] }
    let(:between) { [:move, :x] }

    def core_of(graph)
      resolver.send(:core_loops, graph, resolver.send(:graph_loops, graph)).map(&:sort)
    end

    it "finds a loop of a move and a route, and a decision that only reads it is not in it" do
      graph = { first_move => [first_route], first_route => [first_move], between => [first_move] }
      expect(resolver.send(:graph_loops, graph).map(&:sort)).to eq([[first_move, first_route].sort])
    end

    it "leaves a loop that reads another route-holding loop directly for a later round" do
      graph = { first_move => [first_route, second_move], first_route => [first_move],
                second_move => [second_route], second_route => [second_move] }
      expect(core_of(graph)).to eq([[second_move, second_route].sort])
    end

    it "does the same when the reading goes through a decision that is in no loop" do
      graph = { first_move => [first_route, between], first_route => [first_move], between => [second_move],
                second_move => [second_route], second_route => [second_move] }
      expect(core_of(graph)).to eq([[second_move, second_route].sort])
    end

    it "takes both loops when neither reads the other" do
      graph = { first_move => [first_route], first_route => [first_move], second_move => [second_route], second_route => [second_move] }
      expect(core_of(graph)).to contain_exactly([first_move, first_route].sort, [second_move, second_route].sort)
    end

    it "does not let a loop with no route decision block a loop that has one, and never takes it" do
      graph = { first_move => [first_route, plain_one], first_route => [first_move], plain_one => [plain_two], plain_two => [plain_one] }
      expect(core_of(graph)).to eq([[first_move, first_route].sort])
    end
  end

  it "adjudicates a position of 34 units with a paradox and convoys in under a second (AC-5.5)" do
    base = kase("6.F.28")
    extra = [[:italy, :army, "rom"], [:italy, :army, "ven"], [:italy, :fleet, "nap"], [:austria, :army, "vie"],
             [:austria, :army, "bud"], [:austria, :fleet, "tri"], [:turkey, :army, "con"], [:turkey, :fleet, "ank"]]
    units = base.position.units + extra.map { |power, type, at| Board.unit(power, type, at) }
    expect(units.size).to eq(34)
    holds = extra.map { |power, _, at| O::Hold.new(power: power, at: at.to_sym) }
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = run([Board.position(*units), base.entries.map(&:order) + holds])
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1.0
    expect(result.paradox).to be(true)
  end

  it "reaches the empty-core branch on no seeded board (AC-5.6) and counts the rounds (AC-3.6)" do
    rounds = Hash.new(0)
    boards = Array.new(500) { |i| RandomConvoyBoards.board(Random.new(15_000 + i)) } +
             Array.new(150) { |i| Random.new(34_000 + i).then { |rng| RandomConvoyBoards.board(rng, size: rng.rand(13..34)) } }
    boards.each_with_index do |(position, orders), index|
      resolver = resolver_for(position, orders)
      expect(resolver.safety_net).to be(false), "board #{index}"
      rounds[resolver.rounds] += 1
    end
    puts "rounds of the paradox rule on the seeded boards: #{rounds.sort.to_h}" if ENV["TRUCEBEARER_VERBOSE"]
    expect(rounds.values.sum).to eq(boards.size)
    expect(rounds[1]).to be >= 20   # the rule really fires on the seeded boards
  end
end
