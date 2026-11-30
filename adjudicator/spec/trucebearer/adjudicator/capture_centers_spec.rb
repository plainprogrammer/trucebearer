# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# TA.capture_centers (Story 2 of spec 037).
RSpec.describe "TA.capture_centers" do
  let(:fall) do
    adjustment_board(units: [Board.unit(:germany, :army, "bel"), Board.unit(:france, :army, "mun"),
                             Board.unit(:england, :fleet, "nth"), Board.unit(:italy, :army, "boh")],
                     ownership: { mun: :germany, ber: :germany, par: :france }).then do |position|
      TA::Position.from_h(position.to_h.merge("phase" => "retreat"))
    end
  end

  it "gives a center to the power whose unit stands in it (AC-2.1)" do
    owned = TA.capture_centers(fall).ownership
    expect(owned[:bel]).to eq(:germany)
    expect(owned[:mun]).to eq(:france)
  end

  it "leaves a center without a unit with its owner, and never owns a province that is no center (AC-2.2)" do
    owned = TA.capture_centers(fall).ownership
    expect([owned[:ber], owned[:par]]).to eq(%i[germany france])
    expect(owned.key?(:boh)).to be(false)
    expect(owned.key?(:nth)).to be(false)
    expect(owned.keys.sort).to eq(%i[bel ber mun par])
  end

  it "returns a spring position unchanged (AC-2.3)" do
    spring = TA::Position.from_h(fall.to_h.merge("season" => "spring"))
    expect(TA.capture_centers(spring)).to eq(spring)
  end

  it "changes nothing but ownership, and a dislodged unit captures nothing (AC-2.4)" do
    dislodged = TA::DislodgedUnit.new(unit: Board.unit(:austria, :army, "tri"), attacker_from: :ven, by_convoy: false)
    position = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat,
                                units: [Board.unit(:italy, :army, "tri")], ownership: { tri: :austria },
                                dislodged_units: [dislodged], standoffs: [:gal])
    result = TA.capture_centers(position)
    expect(result.ownership).to eq(tri: :italy)
    expect(result.to_h.except("ownership")).to eq(position.to_h.except("ownership"))
    stale = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [],
                             ownership: { tri: :austria }, dislodged_units: [dislodged], standoffs: [])
    expect(TA.capture_centers(stale).ownership).to eq(tri: :austria)
    expect(position.ownership).to eq(tri: :austria)
  end

  it "feeds the counts after a fall that the movement and retreat phases played (AC-2.5)" do
    movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                units: [Board.unit(:france, :army, "bur"), Board.unit(:france, :army, "pic"),
                                        Board.unit(:france, :army, "par"), Board.unit(:france, :fleet, "bre"),
                                        Board.unit(:germany, :army, "bel")],
                                ownership: { par: :france, bre: :france, mar: :france, spa: :france, bel: :germany }.merge(ber: :germany, kie: :germany, mun: :germany),
                                dislodged_units: [], standoffs: [])
    moved = TA.adjudicate(movement, [O::Hold.new(power: :germany, at: :bel),
                                     O::Move.new(power: :france, at: :pic, destination: L.new(province: :bel)),
                                     O::SupportMove.new(power: :france, at: :bur, from: :pic, to: :bel)])
    settled = TA.adjudicate(moved.position, []).position
    after = TA.capture_centers(settled)
    before_counts = TA.adjustment_counts(movement).find { _1.power == :france }
    after_counts = TA.adjustment_counts(after).find { _1.power == :france }
    expect(after.ownership[:bel]).to eq(:france)
    expect([before_counts.centers, before_counts.units]).to eq([4, 4])
    expect([after_counts.centers, after_counts.units, after_counts.builds, after_counts.disbands]).to eq([5, 4, 1, 0])
  end

  it "refuses an argument that isn't a position, naming it (AC-2.6)" do
    expect { TA.capture_centers(nil) }.to raise_error(TA::InvalidInput, /position.*nil/)
  end
end
