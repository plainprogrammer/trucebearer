# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjustment_boards"
require_relative "../../support/adjustment_reference"

# Random adjustment phases against an independent reference (Story 8 of spec 037).
RSpec.describe "TA.adjudicate on random adjustment phases" do
  boards = AdjustmentBoards.boards(count: 240, seed: 372)
  rows = boards.map { |position, orders| AdjustmentReference.run(position, orders).first }

  it "covers builds, disbands, ignored orders, civil disorder, split coasts and an empty power (AC-8.1)" do
    expect(boards.size).to eq(240)
    expect(rows.count { |list| list.any? { |row| row[2] == :succeeded } }).to be >= 50
    expect(rows.count { |list| list.any? { |row| row[2] == :ignored } }).to be >= 40
    expect(rows.count { |list| list.any? { |row| row[2] == :void } }).to be >= 150
    expect(rows.count { |list| list.any? { |row| row[0] == O::Disband && row[2] == :disbanded && row[3] == false } }).to be >= 60
    expect(boards.count { |position, _| position.units.any? { |unit| unit.location.coast } }).to be >= 20
    expect(boards.count { |position, _| Board.powers.any? { |power| position.ownership.values.count(power).zero? && position.units.any? { |unit| unit.power == power } } }).to be >= 20
  end

  it "gives the outcomes and units the reference gives (AC-8.1)" do
    boards.each_with_index do |(position, orders), index|
      result = TA.adjudicate(position, orders)
      reference_rows, units = AdjustmentReference.run(position, orders)
      actual = result.outcomes.map { |outcome| [outcome.order.class, outcome.order.at, outcome.result, outcome.submitted] }
      expect(actual).to eq(reference_rows), "board #{index}"
      expect(result.position.units.map(&:to_h)).to eq(units), "board #{index}"
      expect(result.paradox).to be(false)
    end
  end

  it "ends each power with its units before, plus the builds made, minus the units removed (AC-8.2)" do
    boards.each_with_index do |(position, orders), index|
      result = TA.adjudicate(position, orders)
      Board.powers.each do |power|
        before = position.units.count { |unit| unit.power == power }
        made = result.outcomes.count { |o| o.order.power == power && o.order.is_a?(O::Build) && o.result == :succeeded }
        removed = result.outcomes.count { |o| o.order.power == power && o.result == :disbanded }
        expect(result.position.units.count { |unit| unit.power == power }).to eq(before + made - removed), "board #{index} #{power}"
        owed = TA.adjustment_counts(position).find { |entry| entry.power == power }.disbands
        expect(removed).to eq(owed), "board #{index} #{power}" if owed.positive?
        expect(made).to be <= TA.adjustment_counts(position).find { |entry| entry.power == power }.builds
      end
    end
  end
end
