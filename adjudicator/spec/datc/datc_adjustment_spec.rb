# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../support/board"
require_relative "../support/datc_adjustment"

# Runs every adjustment fixture of spec/datc/adjustment/ (Story 7 of spec 037). The expectation is read
# from the fixture alone (DatcAdjustment.expected_outcomes, expected_position).
RSpec.describe "DATC adjustment fixtures" do
  cases = DatcAdjustment.load_all

  it "holds exactly the 20 cases: 6.I.1 to 6.I.7, 6.J.1 to 6.J.12 and 6.B.14 (AC-7.1)" do
    expect(cases.map(&:id)).to eq(DatcAdjustment::IDS)
  end

  cases.each do |kase|
    describe kase.id do
      it "gives the counts the fixture says" do
        kase.counts.each do |power, fields|
          entry = TA.adjustment_counts(kase.position).find { |candidate| candidate.power == power }
          expect([entry.builds, entry.disbands]).to eq([fields[:builds], fields[:disbands]]), power.to_s
        end
      end

      kase.orders.each_with_index do |item, index|
        it "checks order #{index + 1} (#{item.order.class.name.split("::").last} at #{item.order.at}) alone" do
          expect(TA.check(kase.position, item.order)).to eq(item.expected)
        end
      end

      it "resolves the phase with the outcomes and units the fixture says" do
        result = TA.adjudicate(kase.position, kase.orders.map(&:order))
        expect(result.outcomes).to eq(DatcAdjustment.expected_outcomes(kase))
        expect(result.position).to eq(DatcAdjustment.expected_position(kase))
        expect(result.paradox).to be(false)
      end

      it "lists exactly the builds and disbands that pass TA.check (AC-5.2, AC-5.3)" do
        Board.powers.each do |power|
          space = Board.map.supply_centers.flat_map do |center|
            [O::Build.new(power: power, at: center, unit_type: :army)] +
              (Board.map.coasts(center).empty? ? [O::Build.new(power: power, at: center, unit_type: :fleet)] :
                Board.map.coasts(center).map { |coast| O::Build.new(power: power, at: center, unit_type: :fleet, coast: coast) })
          end
          expect(TA.legal_builds(kase.position, power)).to match_array(space.select { |order| TA.check(kase.position, order).legal })
        end
        kase.position.units.each do |unit|
          disband = O::Disband.new(power: unit.power, at: unit.location.province)
          expect(TA.legal_orders(kase.position, unit)).to eq(TA.check(kase.position, disband).legal ? [disband] : [])
        end
      end
    end
  end
end
