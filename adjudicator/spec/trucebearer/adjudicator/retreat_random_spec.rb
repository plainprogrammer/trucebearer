# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreat_boards"
require_relative "../../support/retreat_reference"

# Random retreat phases against an independent reference (Story 7 of spec 036).
RSpec.describe "TA.adjudicate on random retreat phases" do
  boards = RetreatBoards.boards(adjudicated: 100, built: 80, seed: 361)
  rows = boards.map { |position, orders| RetreatReference.run(position, orders).first }

  def coast_clash?(orders)
    orders.grep(O::Retreat).group_by { |order| order.destination.province }.values
          .any? { |group| group.size > 1 && group.map { |order| order.destination.coast }.uniq.size > 1 }
  end

  it "covers bounces, void orders, convoyed attacks, split coasts and coast clashes (AC-7.1)" do
    expect(boards.size).to eq(180)
    expect(boards.count { |position, _| position.dislodged_units.any?(&:by_convoy) }).to be >= 10
    expect(boards.count { |position, _| position.dislodged_units.any? { |entry| entry.unit.location.coast } }).to be >= 10
    expect(rows.count { |list| list.any? { |row| row[2] == :bounced } }).to be >= 15
    expect(rows.count { |list| list.any? { |row| row[2] == :void && row[3] } }).to be >= 30
    expect(rows.count { |list| list.any? { |row| row[2] == :succeeded } }).to be >= 30
    expect(boards.each_with_index.count { |(_, orders), index| coast_clash?(orders) && rows[index].count { |row| row[2] == :bounced } >= 2 }).to be >= 5
  end

  it "gives the outcomes and the units the reference gives (AC-7.1, AC-7.2)" do
    boards.each_with_index do |(position, orders), index|
      result = TA.adjudicate(position, orders)
      reference_rows, units = RetreatReference.run(position, orders)
      actual = result.outcomes.map { |outcome| [outcome.order.class, outcome.order.at, outcome.result, outcome.submitted] }
      expect(actual).to eq(reference_rows), "board #{index}"
      expect(result.position.units.map(&:to_h)).to eq(units), "board #{index}"
      expect(result.position.units.map { |unit| unit.location.province }.tally.values.max).to eq(1), "board #{index}"
      expect(result.paradox).to be(false)
    end
  end
end
