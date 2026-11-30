# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/random_convoy_boards"
require_relative "../../support/reference"

# Convoys on seeded random boards (spec 015, Story 8; spec 039, Story 3). Small boards are
# checked against the brute-force reference of spec/support/reference.rb, which says whether a
# board holds a paradox and what every result must be, and, for a flagged board, that the
# fleets the paradox rule turned into holds settle it; large boards are checked for validity,
# and, when no paradox is flagged, for being a consistent result.
RSpec.describe "TA.adjudicate on random boards with convoys" do
  small = Array.new(500) { |index| [index, Random.new(15_000 + index)] }.map do |index, rng|
    position, orders = RandomConvoyBoards.board(rng)
    [index, position, orders, TA.adjudicate(position, orders)]
  end
  large = Array.new(150) { |index| [index, Random.new(34_000 + index)] }.map do |index, rng|
    position, orders = RandomConvoyBoards.board(rng, size: rng.rand(13..34))
    [index, position, orders, TA.adjudicate(position, orders)]
  end

  def turned_fleets(position, orders)
    entries = Reference.entries(position, orders)
    TA.const_get(:Resolver).new(position, entries.map(&:order)).turned_provinces
  end

  def outcome_for(adjudication, entry)
    adjudication.outcomes.find { |o| o.order == entry.order && o.submitted } ||
      adjudication.outcomes.find { |o| o.order.at == entry.province && !o.submitted }
  end

  def placed_once(position, adjudication)
    after = adjudication.position
    (after.units + after.dislodged_units.map(&:unit)).map { |unit| [unit.power, unit.type] }.tally ==
      position.units.map { |unit| [unit.power, unit.type] }.tally
  end

  def no_self_dislodgement(position, adjudication)
    adjudication.position.dislodged_units.none? do |entry|
      position.units.find { |unit| unit.location.province == entry.attacker_from }.power == entry.unit.power
    end
  end

  it "adjudicates every board, builds a valid position, keeps every unit once and dislodges no unit of its own power (AC-8.2)" do
    (small + large).each do |index, position, orders, adjudication|
      expect(adjudication).to be_a(TA::Adjudication), "board #{index}"
      expect(adjudication.outcomes.size).to be >= orders.size
      expect(placed_once(position, adjudication)).to be(true), "board #{index}"
      expect(no_self_dislodgement(position, adjudication)).to be(true), "board #{index}"
    end
  end

  it "sets the flag exactly when the reference finds none or more than one result, and gives the reference's results otherwise (AC-8.3)" do
    small.each do |index, position, orders, adjudication|
      entries = Reference.entries(position, orders)
      solutions = Reference.solutions(entries)
      expect(adjudication.paradox).to be(solutions.size != 1), "board #{index}"
      if adjudication.paradox
        check_paradox_rule(index, position, orders, entries, adjudication)
        next
      end

      wanted = Reference.results(entries, solutions.first)
      entries.each do |entry|
        outcome = outcome_for(adjudication, entry)
        expect([outcome.result, outcome.dislodged]).to eq(wanted.fetch(entry)), "board #{index}, unit at #{entry.province}"
      end
    end
  end

  # A flagged board is settled by the rule (spec 039, AC-3.3): the turned fleets carry a convoyed
  # move and are attacked by a move that shares a cycle of the read graph with its route, and with
  # them carrying nothing the board has one consistent result, which the adjudication gives.
  def check_paradox_rule(index, position, orders, entries, adjudication)
    turned = turned_fleets(position, orders)
    expect(turned).not_to be_empty, "board #{index}"
    graph = Reference.read_graph(entries)
    turned.each do |province|
      fleet = entries.find { |entry| entry.province == province }
      carried = entries.select { |move| move.move? && Reference.convoy?(move, entries) && Reference.carries?(fleet, move) }
      attackers = entries.select { |move| move.move? && move.destination == province }
      expect(carried.product(attackers).any? { |move, attacker| Reference.on_one_cycle?(graph, [:route, move], [:move, attacker]) })
        .to be(true), "board #{index}, fleet in #{province}"
    end
    once = Reference.solutions(entries, turned: turned)
    expect(once.size).to eq(1), "board #{index}"
    wanted = Reference.results(entries, once.first, turned: turned)
    entries.each do |entry|
      outcome = outcome_for(adjudication, entry)
      expect([outcome.result, outcome.dislodged]).to eq(wanted.fetch(entry)), "board #{index}, unit at #{entry.province}"
    end
    expect(adjudication.position.dislodged_units.to_h { |lost| [lost.unit.location.province, [lost.attacker_from, lost.by_convoy]] })
      .to eq(Reference.attackers(entries, once.first)), "board #{index}"
  end

  it "holds each hard shape in at least 20 small boards, counted from the orders and the reference (AC-8.1)" do
    counts = Hash.new(0)
    small.each do |_, position, orders, adjudication|
      entries = Reference.entries(position, orders)
      counts[:convoyed] += 1 if entries.any? { |entry| entry.move? && Reference.convoy?(entry, entries) }
      counts[:carrier_dislodged] += 1 if adjudication.outcomes.any? { |o| o.order.is_a?(O::Convoy) && o.dislodged }
      counts[:turned] += 1 if adjudication.paradox
      counts[:swap_by_convoy] += 1 if Reference.circles(entries).any? { |circle| circle.size == 2 }
      counts[:circle_with_convoy] += 1 if Reference.circles(entries).any? { |circle| circle.size >= 3 && circle.any? { |move| Reference.convoy?(move, entries) } }
      counts[:paradox] += 1 if Reference.paradox?(entries)
      counts[:convoyed_no_paradox] += 1 if entries.any? { |entry| entry.move? && Reference.convoy?(entry, entries) } && !Reference.paradox?(entries)
    end
    expect(counts.values_at(:convoyed, :carrier_dislodged, :swap_by_convoy, :circle_with_convoy, :paradox, :convoyed_no_paradox, :turned).min).to be >= 20,
           counts.inspect
  end

  it "gives a result that is consistent with the conditions on every large board with no paradox flagged (AC-8.2)" do
    large.each do |index, position, orders, adjudication|
      entries = Reference.entries(position, orders)
      if adjudication.paradox
        expect(entries.any? { |entry| entry.move? && Reference.convoy?(entry, entries) }).to be(true), "board #{index}"
        next
      end

      success = entries.select(&:move?).to_h { |entry| [entry, outcome_for(adjudication, entry).result == :succeeded] }
      expect(Reference.consistent?(entries, success)).to be(true), "board #{index}"
      wanted = Reference.results(entries, success)
      entries.each do |entry|
        outcome = outcome_for(adjudication, entry)
        expect([outcome.result, outcome.dislodged]).to eq(wanted.fetch(entry)), "board #{index}, unit at #{entry.province}"
      end
    end
  end

  it "sets the flag only where a move goes by convoy (AC-8.4)" do
    (small + large).select { |*, adjudication| adjudication.paradox }.each do |index, position, orders, _|
      entries = Reference.entries(position, orders)
      expect(entries.any? { |entry| entry.move? && Reference.convoy?(entry, entries) }).to be(true), "board #{index}"
    end
  end

  # The position sorts its units, so the resolver always sees them in the same order; shuffling the
  # orders checks that the orders are matched to their units, not the resolver's internal order.
  it "gives the same flag, position and results for shuffled orders, paradox or not (AC-8.6, AC-3.5 of spec 039)" do
    key = lambda do |adjudication|
      adjudication.outcomes.to_h { |o| [o.order, [o.result, o.submitted, o.dislodged]] }
    end
    (small + large).each_with_index do |(index, position, orders, adjudication), number|
      shuffled = TA.adjudicate(position, orders.shuffle(random: Random.new(number)))
      expect(shuffled.paradox).to be(adjudication.paradox), "board #{index}"
      expect(placed_once(position, shuffled)).to be(true), "board #{index}"
      expect([key.call(shuffled), shuffled.position]).to eq([key.call(adjudication), adjudication.position]), "board #{index}"
    end
  end

  it "adjudicates a position of 34 units with convoys in under a second (AC-8.5)" do
    position, orders = RandomConvoyBoards.board(Random.new(34), size: 34)
    expect(position.units.size).to eq(34)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    TA.adjudicate(position, orders)
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1.0
  end
end
