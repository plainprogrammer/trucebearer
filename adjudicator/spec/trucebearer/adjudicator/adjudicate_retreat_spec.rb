# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.adjudicate for the retreat phase (Story 5 of spec 036).
RSpec.describe "TA.adjudicate for a retreat phase" do
  # Austria's army in Vienna dislodged from Bohemia, Germany's army in Munich dislodged from Silesia
  # and Italy's army in Venice dislodged from Trieste. Germany holds Bohemia and Silesia, Austria
  # Trieste and Russia Budapest.
  let(:position) do
    retreat_board(
      units: [u(:germany, :army, "boh"), u(:germany, :army, "sil"), u(:austria, :army, "tri"), u(:russia, :army, "bud")],
      dislodged: [dislodged_unit(:austria, :army, "vie", :boh), dislodged_unit(:germany, :army, "mun", :sil),
                  dislodged_unit(:italy, :army, "ven", :tri)]
    )
  end

  # [class, at, result, submitted] for each outcome, and where the units stand.
  def kinds(result) = result.outcomes.map { |o| [o.order.class.name.split("::").last, o.order.at, o.result, o.submitted] }
  def provinces(result) = result.position.units.map { |unit| unit.location.province }

  it "places a unit whose retreat nobody else shares (AC-5.1)" do
    result = TA.adjudicate(position, [rt(:austria, :vie, "gal")])
    expect(result.outcomes.first).to eq(TA::Outcome.new(order: rt(:austria, :vie, "gal"), result: :succeeded, submitted: true, dislodged: false))
    expect(result.position.units).to include(u(:austria, :army, "gal"))
    apart = TA.adjudicate(position, [rt(:austria, :vie, "gal"), rt(:germany, :mun, "kie"), rt(:italy, :ven, "apu")])
    expect(apart.outcomes.map(&:result)).to all(eq(:succeeded))
  end

  it "places a fleet on the coast it names (AC-5.1)" do
    fleet = retreat_board(units: [], dislodged: [dislodged_unit(:france, :fleet, "por", :mao)])
    result = TA.adjudicate(fleet, [rt(:france, :por, "spa/sc")])
    expect(result.position.units).to eq([u(:france, :fleet, "spa/sc")])
  end

  it "bounces every legal retreat to one province, whatever the coasts (AC-5.2)" do
    two = TA.adjudicate(position, [rt(:austria, :vie, "tyr"), rt(:germany, :mun, "tyr")])
    expect(two.outcomes.first(2).map(&:result)).to eq(%i[bounced bounced])
    expect(provinces(two)).to match_array(%i[boh sil tri bud])
    three = TA.adjudicate(position, [rt(:austria, :vie, "tyr"), rt(:germany, :mun, "tyr"), rt(:italy, :ven, "tyr")])
    expect(three.outcomes.map(&:result)).to eq(%i[bounced bounced bounced])
    expect(provinces(three)).to match_array(%i[boh sil tri bud])
    seas = retreat_board(units: [], dislodged: [dislodged_unit(:russia, :fleet, "bla", :ank), dislodged_unit(:turkey, :fleet, "aeg", :ion)])
    split = TA.adjudicate(seas, [rt(:russia, :bla, "bul/ec"), rt(:turkey, :aeg, "bul/sc")])
    expect(split.outcomes.map(&:result)).to eq(%i[bounced bounced])
    expect(split.position.units).to eq([])
  end

  it "disbands a unit with no order, one whose order is illegal, and one that asked to (AC-5.3)" do
    result = TA.adjudicate(position, [rt(:austria, :vie, "boh"), db(:italy, :ven)])
    expect(kinds(result)).to eq([["Retreat", :vie, :void, true], ["Disband", :ven, :disbanded, true],
                                 ["Disband", :mun, :disbanded, false], ["Disband", :vie, :disbanded, false]])
    expect(provinces(result)).to match_array(%i[boh sil tri bud])
  end

  it "voids movement orders in a retreat phase and leaves the other units where they stood (AC-5.4)" do
    result = TA.adjudicate(position, [O::Hold.new(power: :germany, at: :boh), O::Hold.new(power: :austria, at: :vie)])
    expect(kinds(result).first(2)).to eq([["Hold", :boh, :void, true], ["Hold", :vie, :void, true]])
    expect(provinces(result)).to include(:boh)
    expect(kinds(result).drop(2).map { |row| row.values_at(0, 2, 3) }.uniq).to eq([["Disband", :disbanded, false]])
  end

  it "voids an order from a power that doesn't own the unit, and keeps the owner's (AC-5.5)" do
    result = TA.adjudicate(position, [rt(:france, :vie, "gal"), rt(:austria, :vie, "tyr")])
    expect(kinds(result).first(2)).to eq([["Retreat", :vie, :void, true], ["Retreat", :vie, :succeeded, true]])
  end

  it "doesn't make a retreat illegal because another unit retreats to the same province (AC-5.6)" do
    orders = [rt(:austria, :vie, "tyr"), rt(:germany, :mun, "tyr")]
    expect(orders.map { |order| TA.check(position, order).legal }).to eq([true, true])
    expect(TA.adjudicate(position, orders).outcomes.first(2).map(&:result)).to eq(%i[bounced bounced])
  end

  it "builds a settled position and sets no paradox (AC-5.7)" do
    owned = TA::Position.from_h(position.to_h.merge("ownership" => { "bud" => "austria" }))
    result = TA.adjudicate(owned, [rt(:austria, :vie, "gal")])
    after = result.position
    expect([after.season, after.year, after.phase]).to eq([:fall, 1901, :retreat])
    expect(after.dislodged_units).to eq([])
    expect(after.standoffs).to eq([])
    expect(after.ownership).to eq(owned.ownership)
    expect(after.units).to include(*owned.units)
    expect(result.paradox).to be(false)
    expect(TA::Adjudication.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
  end

  it "resolves a settled position to itself, with no outcomes (AC-5.8)" do
    [[], [:gal]].each do |standoffs|
      settled = retreat_board(units: [u(:germany, :army, "boh")], dislodged: [], standoffs: standoffs)
      result = TA.adjudicate(settled, [])
      expect(result.outcomes).to eq([])
      expect(result.position).to eq(retreat_board(units: [u(:germany, :army, "boh")], dislodged: []))
    end
  end

  it "raises for the inputs it refuses (AC-5.9)" do
    adjustment = TA::Position.from_h(position.to_h.merge("phase" => "adjustment"))
    expect { TA.adjudicate(position, [db(:austria, :vie), db(:austria, :vie)]) }.to raise_error(TA::InvalidInput, /austria.*vie/)
    expect { TA.adjudicate(position, [rt(:austria, :vie, "gal"), db(:austria, :vie)]) }.to raise_error(TA::InvalidInput, /austria.*vie/)
    expect { TA.adjudicate(position, [O::Hold.new(power: :austria, at: :vie), rt(:austria, :vie, "gal")]) }.to raise_error(TA::InvalidInput, /austria.*vie/)
    expect { TA.adjudicate(position, [:retreat]) }.to raise_error(TA::InvalidInput, /:retreat/)
    expect { TA.adjudicate(position, nil) }.to raise_error(TA::InvalidInput, /orders/)
    expect { TA.adjudicate(nil, []) }.to raise_error(TA::InvalidInput, /position/)
    expect { TA.adjudicate(adjustment, []) }.to raise_error(TA::InvalidInput, /adjustment/)
  end

  it "voids a retreat order given in a movement phase and changes nothing else (AC-5.10)" do
    start = TA::Map.classic.starting_position
    orders = [O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth))]
    stray = [rt(:england, :wal, "yor"), db(:france, :par)]
    plain = TA.adjudicate(start, orders)
    with = TA.adjudicate(start, orders + stray)
    expect(with.outcomes.select { |o| stray.include?(o.order) }.map(&:result)).to eq(%i[void void])
    expect(with.outcomes.reject { |o| stray.include?(o.order) }).to eq(plain.outcomes)
    expect(with.position).to eq(plain.position)
  end

  it "lets a legal retreat succeed beside an illegal one to the same province, in either order (AC-5.11)" do
    kiel = retreat_board(
      units: [u(:germany, :army, "kie"), u(:germany, :army, "mun"), u(:russia, :army, "pru"), u(:russia, :army, "sil")],
      dislodged: [dislodged_unit(:england, :army, "kie", :ber), dislodged_unit(:germany, :army, "pru", :war)]
    )
    illegal = rt(:england, :kie, "ber")   # the province the attack came from
    legal = rt(:germany, :pru, "ber")
    [[illegal, legal], [legal, illegal]].each do |orders|
      result = TA.adjudicate(kiel, orders)
      expect(result.outcomes.first(2).to_h { |o| [o.order.at, o.result] }).to eq(kie: :void, pru: :succeeded)
      expect(result.position.units).to include(u(:germany, :army, "ber"))
    end
  end
end
