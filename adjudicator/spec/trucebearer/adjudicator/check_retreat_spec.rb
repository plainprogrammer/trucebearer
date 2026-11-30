# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.check for retreat-phase orders (Story 3 of spec 036).
RSpec.describe "TA.check for retreat orders" do
  # Italy's army in Marseilles dislodged from Gascony; French armies in Marseilles (the attacker)
  # and Burgundy; Piedmont left empty by a standoff.
  let(:position) do
    retreat_board(units: [u(:france, :army, "mar"), u(:france, :army, "bur")],
                  dislodged: [dislodged_unit(:italy, :army, "mar", :gas)], standoffs: [:pie])
  end
  # A fleet dislodged in the Gulf of Lyon, which touches only the south coast of Spain.
  let(:fleet_position) do
    retreat_board(units: [u(:france, :fleet, "wes")], dislodged: [dislodged_unit(:italy, :fleet, "gol", :tys)])
  end

  def verdict(position, order) = Board.verdict(position, order)

  it "accepts a legal retreat and a disband (AC-3.1)" do
    expect(verdict(position, rt(:italy, :mar, "spa"))).to eq([])
    expect(verdict(position, db(:italy, :mar))).to eq([])
    expect(TA.check(position, rt(:italy, :mar, "spa"))).to eq(TA::CheckResult.new(legal: true, reasons: []))
  end

  {
    "own_province" => [:position, -> { rt(:italy, :mar, "mar") }, :own_province],
    "not_reachable" => [:position, -> { rt(:italy, :mar, "par") }, :not_reachable],
    "coast_not_allowed" => [:position, -> { rt(:italy, :mar, "spa/nc") }, :coast_not_allowed],
    "attacker_province" => [:position, -> { rt(:italy, :mar, "gas") }, :attacker_province],
    "occupied" => [:position, -> { rt(:italy, :mar, "bur") }, :occupied],
    "standoff" => [:position, -> { rt(:italy, :mar, "pie") }, :standoff],
    "no_such_unit" => [:position, -> { rt(:italy, :par, "bur") }, :no_such_unit],
    "foreign_unit" => [:position, -> { rt(:france, :mar, "spa") }, :foreign_unit],
    "coast_required" => [:fleet_position, -> { rt(:italy, :gol, "spa") }, :coast_required],
    "coast_unreachable" => [:fleet_position, -> { rt(:italy, :gol, "spa/nc") }, :coast_unreachable]
  }.each do |name, (which, build, reason)|
    it "gives #{name} (AC-3.2)" do
      expect(verdict(public_send(which), instance_exec(&build))).to eq([reason])
    end
  end

  it "gives wrong_phase for a retreat order in a movement position (AC-3.2, AC-3.4)" do
    movement = Board.position(u(:italy, :army, "mar"))
    expect(verdict(movement, rt(:italy, :mar, "spa"))).to eq([:wrong_phase])
    expect(verdict(movement, db(:italy, :mar))).to eq([:wrong_phase])
  end

  it "gives wrong_phase for every class in an adjustment position (AC-3.6)" do
    adjustment = TA::Position.from_h(position.to_h.merge("phase" => "adjustment"))
    [rt(:italy, :mar, "spa"), db(:italy, :mar), O::Hold.new(power: :italy, at: :mar)].each do |order|
      expect(verdict(adjustment, order)).to eq([:wrong_phase])
    end
  end

  it "gives wrong_phase for each of the six movement orders in a retreat position (AC-3.4)" do
    movement_orders = [O::Hold.new(power: :italy, at: :mar),
                       O::Move.new(power: :italy, at: :mar, destination: L.new(province: :spa)),
                       O::MoveViaConvoy.new(power: :italy, at: :mar, to: :gas),
                       O::SupportHold.new(power: :france, at: :bur, target: :mar),
                       O::SupportMove.new(power: :france, at: :bur, from: :mar, to: :gas),
                       O::Convoy.new(power: :italy, at: :gol, from: :mar, to: :spa)]
    movement_orders.each { |order| expect(verdict(position, order)).to eq([:wrong_phase]) }
  end

  it "gives the first reason in the table when several fail (AC-3.3)" do
    expect(verdict(position, rt(:france, :mar, "mar"))).to eq([:foreign_unit])   # not the owner, and the unit's own province
    expect(verdict(position, rt(:italy, :mar, "mar"))).to eq([:own_province])    # own province, though not reachable either
    expect(verdict(position, rt(:italy, :par, "mar"))).to eq([:no_such_unit])    # no dislodged unit there, and not reachable
    expect(verdict(fleet_position, rt(:italy, :gol, "spa/nc"))).to eq([:coast_unreachable])
  end

  it "tries the coast before the attacker's province, the attacker's province before occupied (AC-3.3)" do
    # A fleet dislodged in the Gulf of Lyon by an attack from Spain: the whole of Spain is closed, but a
    # missing or wrong coast is reported first, and only a coast it reaches gets as far as the attacker.
    from_spain = retreat_board(units: [u(:france, :fleet, "wes")], dislodged: [dislodged_unit(:italy, :fleet, "gol", :spa)])
    expect(verdict(from_spain, rt(:italy, :gol, "spa"))).to eq([:coast_required])
    expect(verdict(from_spain, rt(:italy, :gol, "spa/nc"))).to eq([:coast_unreachable])
    expect(verdict(from_spain, rt(:italy, :gol, "spa/sc"))).to eq([:attacker_province])
    # The attacker's province is closed even when another unit now stands in it.
    held = retreat_board(units: [u(:france, :army, "mar"), u(:germany, :army, "gas")], dislodged: [dislodged_unit(:italy, :army, "mar", :gas)])
    expect(verdict(held, rt(:italy, :mar, "gas"))).to eq([:attacker_province])
  end

  it "gives no_such_unit for a unit that wasn't dislodged (AC-3.5)" do
    expect(verdict(position, rt(:france, :bur, "par"))).to eq([:no_such_unit])
  end

  it "accepts the three new reasons in a check result, and every earlier one (AC-8.3)" do
    %i[attacker_province occupied standoff].each do |reason|
      expect(TA::CheckResult.new(legal: false, reasons: [reason]).reasons).to eq([reason])
    end
    expect(TA::CheckResult::REASONS).to include(:wrong_phase, :not_on_chain)
  end

  it "raises for an order that isn't one of the eight classes, or a position that isn't one (AC-3.7)" do
    [nil, :hold, { "type" => "hold" }].each do |bad|
      expect { TA.check(position, bad) }.to raise_error(TA::InvalidInput, /#{Regexp.escape(bad.inspect)}/)
    end
    expect { TA.check(nil, rt(:italy, :mar, "spa")) }.to raise_error(TA::InvalidInput, /nil/)
  end
end
