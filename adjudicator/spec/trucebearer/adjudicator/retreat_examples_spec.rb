# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Every Ruby example in docs/interface.md under "## Retreats" (AC-9.1), built as the document builds it.
RSpec.describe "docs/interface.md examples: retreats" do
  let(:vienna) do
    TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, ownership: {},
                     dislodged_units: [], standoffs: [],
                     units: [TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie)),
                             TA::Unit.new(power: :germany, type: :army, location: L.new(province: :boh)),
                             TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr))])
  end
  let(:retreat) do
    TA.adjudicate(vienna, [O::Hold.new(power: :austria, at: :vie),
                           O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
                           O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)]).position
  end
  let(:austrian_army) { TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie)) }
  let(:convoyed) do
    TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :retreat, ownership: {}, standoffs: [],
                     units: [TA::Unit.new(power: :france, type: :army, location: L.new(province: :mar)),
                             TA::Unit.new(power: :france, type: :army, location: L.new(province: :bur))],
                     dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar)),
                                                             attacker_from: :gas, by_convoy: true)])
  end
  let(:italian_army) { TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar)) }

  it "gives the hash forms of the two retreat-phase orders" do
    expect(O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal)).to_h)
      .to eq("format" => 1, "type" => "retreat", "power" => "austria", "at" => "vie",
             "destination" => { "province" => "gal", "coast" => nil })
    expect(O::Disband.new(power: :austria, at: :vie).to_h)
      .to eq("format" => 1, "type" => "disband", "power" => "austria", "at" => "vie")
  end

  it "lists where a dislodged unit may retreat to" do
    expect(retreat.phase).to eq(:retreat)
    expect(TA.retreat_options(retreat, austrian_army)).to eq([L.new(province: :bud), L.new(province: :gal), L.new(province: :tri)])
    expect(TA.retreat_options(retreat, TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr)))).to eq([])
  end

  it "offers the origin of a convoyed attack, and closes a standoff province" do
    expect(TA.retreat_options(convoyed, italian_army)).to eq([L.new(province: :gas), L.new(province: :pie), L.new(province: :spa)])
    by_land = TA::Position.from_h(convoyed.to_h.merge("dislodged_units" => [convoyed.dislodged_units.first.to_h.merge("by_convoy" => false)]))
    expect(TA.retreat_options(by_land, italian_army)).to eq([L.new(province: :pie), L.new(province: :spa)])
    contested = TA::Position.from_h(convoyed.to_h.merge("standoffs" => ["pie"]))
    expect(TA.retreat_options(contested, italian_army)).to eq([L.new(province: :gas), L.new(province: :spa)])
  end

  it "lists the legal orders, the disband first" do
    listed = TA.legal_orders(retreat, austrian_army)
    expect(listed.first).to eq(O::Disband.new(power: :austria, at: :vie))
    expect(listed.drop(1).map { |order| order.destination.province }).to eq(%i[bud gal tri])
    expect(TA.legal_orders(retreat, TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr)))).to eq([])
  end

  it "checks retreat orders" do
    to = ->(province) { O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: province)) }
    expect(TA.check(retreat, to.(:bud)).legal).to be(true)
    expect(TA.check(retreat, to.(:boh)).reasons).to eq([:attacker_province])
    expect(TA.check(retreat, to.(:tyr)).reasons).to eq([:occupied])
    expect(TA.check(retreat, to.(:par)).reasons).to eq([:not_reachable])
    expect(TA.check(retreat, O::Disband.new(power: :austria, at: :vie)).legal).to be(true)
    expect(TA.check(retreat, O::Hold.new(power: :austria, at: :vie)).reasons).to eq([:wrong_phase])
    expect(TA.check(vienna, to.(:gal)).reasons).to eq([:wrong_phase])
  end

  it "resolves a retreat phase" do
    moved = TA.adjudicate(retreat, [O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal))])
    expect(moved.outcomes.map(&:result)).to eq([:succeeded])
    expect(moved.position.units.any? { |unit| unit.power == :austria && unit.location.province == :gal }).to be(true)
    expect([moved.position.phase, moved.position.dislodged_units, moved.position.standoffs, moved.paradox]).to eq([:retreat, [], [], false])
    gone = TA.adjudicate(retreat, [])
    expect(gone.outcomes).to eq([TA::Outcome.new(order: O::Disband.new(power: :austria, at: :vie), result: :disbanded,
                                                 submitted: false, dislodged: false)])
    expect(gone.position.units.any? { |unit| unit.power == :austria }).to be(false)
  end

  it "bounces retreats to one province, whatever the coasts" do
    clash = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {}, standoffs: [], units: [],
                             dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :bla)), attacker_from: :ank, by_convoy: false),
                                               TA::DislodgedUnit.new(unit: TA::Unit.new(power: :turkey, type: :fleet, location: L.new(province: :aeg)), attacker_from: :ion, by_convoy: false)])
    both = TA.adjudicate(clash, [O::Retreat.new(power: :russia, at: :bla, destination: L.new(province: :bul, coast: :ec)),
                                 O::Retreat.new(power: :turkey, at: :aeg, destination: L.new(province: :bul, coast: :sc))])
    expect(both.outcomes.map(&:result)).to eq(%i[bounced bounced])
    expect(both.position.units).to eq([])
  end

  it "no longer raises for a retreat position, and still raises for an adjustment one" do
    expect(TA.adjudicate(retreat, []).position.dislodged_units).to eq([])
    adjustment = TA::Position.from_h(retreat.to_h.merge("phase" => "adjustment"))
    expect { TA.adjudicate(adjustment, []) }.to raise_error(TA::InvalidInput)
  end
end
