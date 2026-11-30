# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../support/board"
require_relative "../support/datc_retreat"

# Runs every retreat fixture of spec/datc/retreat/ (Story 6 of spec 036): the movement phase is
# adjudicated first, and the retreat position it gives must be the one the fixture says, so the
# standoffs and the by-convoy flags of 6.H.6, 6.H.9, 6.H.11, 6.H.12, 6.H.17 and 6.F.7 come from the
# engine. The expectation is read from the fixture alone (DatcRetreat.expected_outcomes).
RSpec.describe "DATC retreat fixtures" do
  cases = DatcRetreat.load_all

  it "holds exactly the 18 cases" do
    expect(cases.map(&:id)).to eq(DatcRetreat::IDS)
  end

  cases.each do |kase|
    describe kase.id do
      let(:movement) { TA.adjudicate(kase.position, kase.orders) }
      let(:retreat_position) { movement.position }

      it "ends the movement phase in the retreat position the fixture says (AC-6.2)" do
        expect(movement.paradox).to be(false)
        expect(retreat_position.dislodged_units).to eq(kase.dislodged.map(&:entry))
        expect(retreat_position.standoffs).to eq(kase.standoffs)
      end

      it "gives each dislodged unit the options the fixture says" do
        kase.dislodged.each do |item|
          expect(TA.retreat_options(retreat_position, item.entry.unit)).to eq(item.options), item.entry.unit.inspect
        end
      end

      kase.retreats.each_with_index do |item, index|
        it "checks retreat order #{index + 1} (#{item.order.class.name.split("::").last} at #{item.order.at})" do
          expect(TA.check(retreat_position, item.order)).to eq(item.expected)
        end
      end

      it "resolves the retreats with the outcomes and units the fixture says" do
        result = TA.adjudicate(retreat_position, kase.retreats.map(&:order))
        expect(result.outcomes).to eq(DatcRetreat.expected_outcomes(kase))
        expect(result.position).to eq(DatcRetreat.expected_position(kase))
        expect(result.paradox).to be(false)
      end

      it "lists exactly the retreat and disband orders that pass TA.check, for each dislodged unit (AC-4.1)" do
        retreat_position.dislodged_units.each do |entry|
          unit = entry.unit
          at = unit.location.province
          space = [O::Disband.new(power: unit.power, at: at)] +
                  Board.locations.map { |to| O::Retreat.new(power: unit.power, at: at, destination: to) }
          passing = space.select { |order| TA.check(retreat_position, order).legal }
          expect(TA.legal_orders(retreat_position, unit)).to match_array(passing)
        end
      end

      it "gives the same result for the orders given in any order" do
        orders = kase.retreats.map(&:order)
        baseline = TA.adjudicate(retreat_position, orders)
        arrangements = orders.size <= 4 ? orders.permutation.to_a : Array.new(6) { |seed| orders.shuffle(random: Random.new(seed)) }
        arrangements.each do |arranged|
          other = TA.adjudicate(retreat_position, arranged)
          expect([other.outcomes.to_h { |o| [o.order, [o.result, o.submitted]] }, other.position])
            .to eq([baseline.outcomes.to_h { |o| [o.order, [o.result, o.submitted]] }, baseline.position])
        end
      end
    end
  end
end
