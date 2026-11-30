# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"
require_relative "../../support/adjustment_boards"

# TA.legal_builds, TA.legal_orders in an adjustment position, and their agreement with TA.check (Story 5 of spec 037).
RSpec.describe "legal builds and legal disbands" do
  let(:russia) { adjustment_board(ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia }) }
  let(:samples) { AdjustmentBoards.positions(count: 120, seed: 371) }

  it "lists the builds of a power with four builds due, in the order of the interface (AC-5.1)" do
    expect(TA.legal_builds(russia, :russia)).to eq(
      [bd(:russia, :mos, :army), bd(:russia, :sev, :army), bd(:russia, :sev, :fleet), bd(:russia, :stp, :army),
       bd(:russia, :stp, :fleet, :nc), bd(:russia, :stp, :fleet, :sc), bd(:russia, :war, :army)]
    )
  end

  it "lists exactly the builds that pass TA.check, over every center, unit type and coast (AC-5.2)" do
    space = lambda do |power|
      Board.map.supply_centers.flat_map do |center|
        coasts = Board.map.coasts(center)
        [bd(power, center, :army)] + [bd(power, center, :fleet)] + coasts.flat_map { |coast| [bd(power, center, :fleet, coast), bd(power, center, :army, coast)] }
      end
    end
    (samples + [russia]).each_with_index do |position, index|
      Board.powers.each do |power|
        passing = space.call(power).select { |order| TA.check(position, order).legal }
        expect(TA.legal_builds(position, power)).to match_array(passing), "sample #{index}, #{power}"
      end
    end
  end

  it "lists the disband of each unit exactly when it passes TA.check, and every listed order passes (AC-5.3)" do
    samples.each_with_index do |position, index|
      position.units.each do |unit|
        order = O::Disband.new(power: unit.power, at: unit.location.province)
        expected = TA.check(position, order).legal ? [order] : []
        expect(TA.legal_orders(position, unit)).to eq(expected), "sample #{index}, #{unit.inspect}"
      end
    end
  end

  it "holds no duplicate, names the power, and is sorted: province, army before fleet, coast (AC-5.4)" do
    samples.each do |position|
      Board.powers.each do |power|
        list = TA.legal_builds(position, power)
        expect(list).to eq(list.uniq)
        expect(list.map(&:power).uniq - [power]).to eq([])
        expect(list.map { |order| [order.at.to_s, order.unit_type == :army ? 0 : 1, order.coast.to_s] }).to eq(list.map { |order| [order.at.to_s, order.unit_type == :army ? 0 : 1, order.coast.to_s] }.sort)
      end
    end
  end

  it "gives the same list for the same position and power, built twice or rebuilt from the hash form, and changes nothing (AC-5.5)" do
    position = samples.first
    again = TA::Position.from_h(JSON.parse(JSON.generate(position.to_h)))
    before = position.to_h
    Board.powers.each { |power| expect(TA.legal_builds(again, power)).to eq(TA.legal_builds(position, power)) }
    expect(position.to_h).to eq(before)
  end

  it "is empty outside an adjustment phase, for a power with no builds due, and for a unit that needn't go (AC-5.6)" do
    movement = Board.position(Board.unit(:russia, :army, "mos"))
    expect(TA.legal_builds(movement, :russia)).to eq([])
    expect(TA.legal_builds(TA::Position.from_h(russia.to_h.merge("phase" => "retreat")), :russia)).to eq([])
    expect(TA.legal_builds(russia, :france)).to eq([])
    balanced = adjustment_board(units: [Board.unit(:france, :army, "par")], ownership: { par: :france })
    expect(TA.legal_orders(balanced, Board.unit(:france, :army, "par"))).to eq([])
    over = adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")], ownership: { par: :france })
    expect(TA.legal_orders(over, Board.unit(:france, :army, "par"))).to eq([db(:france, :par)])
    expect(TA.legal_orders(over, Board.unit(:france, :army, "bur"))).to eq([])
    expect(TA.legal_orders(over, Board.unit(:france, :fleet, "bre"))).to eq([])
  end

  it "refuses arguments of the wrong class, naming them (AC-5.7)" do
    expect { TA.legal_builds(nil, :russia) }.to raise_error(TA::InvalidInput, /position/)
    expect { TA.legal_builds(russia, :nobody) }.to raise_error(TA::InvalidInput, /nobody/)
    expect { TA.legal_builds(russia, "russia") }.to raise_error(TA::InvalidInput, /"russia"/)
    expect { TA.legal_orders(russia, nil) }.to raise_error(TA::InvalidInput, /unit/)
    expect { TA.legal_orders(nil, Board.unit(:russia, :army, "mos")) }.to raise_error(TA::InvalidInput, /position/)
  end
end
