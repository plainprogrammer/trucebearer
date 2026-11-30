# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"
require_relative "../../support/retreat_boards"

# TA.legal_orders in a retreat position, and its agreement with TA.check (Story 4 of spec 036).
RSpec.describe "TA.legal_orders for dislodged units" do
  let(:marseilles) do
    retreat_board(units: [u(:france, :army, "mar"), u(:france, :army, "bur")],
                  dislodged: [dislodged_unit(:italy, :army, "mar", :gas, by_convoy: true)])
  end
  let(:army) { u(:italy, :army, "mar") }

  it "lists the disband first, then one retreat for each option (AC-1.2, AC-4.2, AC-4.5)" do
    listed = TA.legal_orders(marseilles, army)
    expect(listed.first).to eq(db(:italy, :mar))
    expect(listed.drop(1)).to all(be_a(O::Retreat))
    expect(listed.drop(1).map(&:destination)).to eq(TA.retreat_options(marseilles, army))
    expect(TA.retreat_options(marseilles, army)).to eq(locations("gas", "pie", "spa"))
    expect(listed.uniq.size).to eq(listed.size)
    expect(listed.map(&:power).uniq).to eq([:italy])
    expect(listed.map(&:at).uniq).to eq([:mar])
  end

  it "lists the disband alone for a unit with no option (AC-1.3)" do
    portugal = retreat_board(units: [u(:france, :fleet, "mao")], dislodged: [dislodged_unit(:england, :fleet, "por", :spa)])
    fleet = u(:england, :fleet, "por")
    expect(TA.retreat_options(portugal, fleet)).to eq([])
    expect(TA.legal_orders(portugal, fleet)).to eq([db(:england, :por)])
  end

  it "is empty where it was empty before, and the movement phase is untouched (AC-4.4)" do
    expect(TA.legal_orders(marseilles, u(:france, :army, "bur"))).to eq([])
    expect(TA.legal_orders(Board.position(army), army)).to include(O::Hold.new(power: :italy, at: :mar))
    adjustment = TA::Position.from_h(marseilles.to_h.merge("phase" => "adjustment"))
    expect(TA.legal_orders(adjustment, army)).to eq([])
  end

  it "gives the same list on every call and from a rebuilt position, and changes nothing (AC-4.3)" do
    before = marseilles.to_h
    first = TA.legal_orders(marseilles, army)
    expect(TA.legal_orders(marseilles, army)).to eq(first)
    expect(TA.legal_orders(TA::Position.from_h(JSON.parse(JSON.generate(before))), army)).to eq(first)
    expect(marseilles.to_h).to eq(before)
  end

  describe "agreement with TA.check (AC-4.1)" do
    samples = RetreatBoards.positions(adjudicated: 100, built: 80, seed: 36)

    it "lists exactly the retreat and disband orders that pass TA.check, for every dislodged unit" do
      expect(samples.size).to eq(180)
      expect(samples.count { |position| position.dislodged_units.any?(&:by_convoy) }).to be >= 10
      expect(samples.count { |position| position.dislodged_units.any? { |entry| entry.unit.location.coast } }).to be >= 10
      checked = 0
      samples.each_with_index do |position, index|
        position.dislodged_units.each do |entry|
          unit = entry.unit
          at = unit.location.province
          listed = TA.legal_orders(position, unit)
          space = [O::Disband.new(power: unit.power, at: at)] +
                  Board.locations.map { |to| O::Retreat.new(power: unit.power, at: at, destination: to) }
          passing = space.select { |order| TA.check(position, order).legal }
          expect(listed.map(&:to_h).sort_by(&:to_s)).to eq(passing.map(&:to_h).sort_by(&:to_s)), "board #{index}, #{at}"
          expect(listed.all? { |order| TA.check(position, order).legal }).to be(true)
          checked += 1
        end
      end
      expect(checked).to be >= 180
    end
  end
end
