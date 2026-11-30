# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"
require_relative "../../support/reasons_table"

# TA.check for builds, and for disbands in an adjustment position (Stories 3 and 4 of spec 037).
RSpec.describe "TA.check in the adjustment phase" do
  def verdict(position, order) = Board.verdict(position, order)

  # Russia owns its four home centers and has no unit: four builds due.
  let(:russia) do
    adjustment_board(ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia })
  end
  # France owns Paris and has two armies: one disband due.
  let(:france) do
    adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")], ownership: { par: :france })
  end

  describe "a legal build (AC-3.1)" do
    it "is legal for an army in an owned empty home center, a fleet on a coast, and a fleet naming a split coast" do
      [bd(:russia, :mos, :army), bd(:russia, :sev, :army), bd(:russia, :sev, :fleet),
       bd(:russia, :stp, :army), bd(:russia, :stp, :fleet, :nc), bd(:russia, :stp, :fleet, :sc)].each do |order|
        expect(TA.check(russia, order)).to eq(TA::CheckResult.new(legal: true, reasons: [])), order.inspect
      end
    end
  end

  describe "one example of each reason (AC-3.2)" do
    let(:movement) { Board.position }
    let(:retreat) { TA::Position.from_h(russia.to_h.merge("phase" => "retreat")) }
    let(:balanced) { adjustment_board(units: [Board.unit(:russia, :army, "mos")], ownership: { mos: :russia }) }
    let(:occupied) { adjustment_board(units: [Board.unit(:germany, :army, "mos")], ownership: { mos: :russia, sev: :russia }) }
    let(:cases) do
      {
        wrong_phase: [movement, bd(:russia, :mos, :army)],
        no_builds_due: [balanced, bd(:russia, :mos, :army)],
        not_home_center: [russia, bd(:russia, :bel, :army)],
        center_not_owned: [adjustment_board(ownership: { mos: :russia, war: :russia }), bd(:russia, :sev, :army)],
        occupied: [occupied, bd(:russia, :mos, :army)],
        fleet_not_allowed: [russia, bd(:russia, :mos, :fleet)],
        coast_not_allowed: [russia, bd(:russia, :stp, :army, :nc)],
        coast_required: [russia, bd(:russia, :stp, :fleet)]
      }
    end

    it "gives exactly that one reason" do
      expect(cases.keys).to eq(ReasonsTable.row("Build"))
      cases.each { |reason, (position, order)| expect(verdict(position, order)).to eq([reason]), reason.to_s }
    end
  end

  describe "the precedence (AC-3.3)" do
    # Each pair of neighbouring reasons that one build can fail together. Fleet-not-allowed, coast-not-allowed
    # and coast-required are about different unit types and a fleet can't be built inland with a coast, so
    # those three exclude each other and each is pinned by its own example in the table above.
    it "gives the first reason when a build fails two conditions at once" do
      row = ReasonsTable.row("Build")
      balanced = adjustment_board(units: [Board.unit(:russia, :army, "mos")], ownership: { mos: :russia })
      unowned_and_occupied = adjustment_board(units: [Board.unit(:germany, :army, "sev")], ownership: { mos: :russia, war: :russia })
      inland_and_occupied = adjustment_board(units: [Board.unit(:germany, :army, "mos")], ownership: { mos: :russia, sev: :russia })
      pairs = [[:no_builds_due, :not_home_center, balanced, bd(:russia, :bel, :army)],
               [:not_home_center, :center_not_owned, russia, bd(:russia, :bur, :army)],
               [:center_not_owned, :occupied, unowned_and_occupied, bd(:russia, :sev, :army)],
               [:occupied, :fleet_not_allowed, inland_and_occupied, bd(:russia, :mos, :fleet)]]
      pairs.each do |first, second, position, order|
        expect(row.index(first)).to be < row.index(second)
        expect(verdict(position, order)).to eq([first]), "#{first} before #{second}"
      end
    end

    it "never gives :wrong_phase with another reason (AC-3.3)" do
      expect(verdict(Board.position, bd(:germany, :bel, :fleet))).to eq([:wrong_phase])
    end
  end

  describe "the DATC build cases, one illegal build each (AC-3.4)" do
    it "gives the reasons the cases need: 6.I.2, 6.I.3, 6.I.4, 6.I.5, 6.I.6 and 6.B.14" do
      expect(verdict(adjustment_board(ownership: { mos: :russia }), bd(:russia, :mos, :fleet))).to eq([:fleet_not_allowed])
      expect(verdict(adjustment_board(units: [Board.unit(:germany, :army, "ber")], ownership: { ber: :germany, war: :germany }),
                     bd(:germany, :ber, :army))).to eq([:occupied])
      expect(verdict(adjustment_board(units: [Board.unit(:russia, :fleet, "stp/sc")], ownership: { mos: :russia, stp: :russia }),
                     bd(:russia, :stp, :fleet, :nc))).to eq([:occupied])
      expect(verdict(adjustment_board(units: [Board.unit(:germany, :fleet, "bal")], ownership: { hol: :germany, war: :germany }),
                     bd(:germany, :ber, :army))).to eq([:center_not_owned])
      expect(verdict(adjustment_board(units: [Board.unit(:germany, :army, "hol")], ownership: { war: :germany, hol: :germany }),
                     bd(:germany, :war, :army))).to eq([:not_home_center])
      expect(verdict(adjustment_board(ownership: { stp: :russia }), bd(:russia, :stp, :fleet))).to eq([:coast_required])
    end
  end

  it "is occupied by a unit of another power, and by a unit on the other coast (AC-3.6)" do
    foreign = adjustment_board(units: [Board.unit(:germany, :army, "mos")], ownership: { mos: :russia, war: :russia })
    expect(verdict(foreign, bd(:russia, :mos, :army))).to eq([:occupied])
    other_coast = adjustment_board(units: [Board.unit(:russia, :fleet, "stp/nc")], ownership: { stp: :russia, mos: :russia })
    expect(verdict(other_coast, bd(:russia, :stp, :fleet, :sc))).to eq([:occupied])
  end

  describe "a build in another phase, and other classes in this one (AC-3.5)" do
    it "is :wrong_phase in a movement and a retreat position" do
      retreat = TA::Position.from_h(russia.to_h.merge("phase" => "retreat"))
      [Board.position, retreat].each { |position| expect(verdict(position, bd(:russia, :mos, :army))).to eq([:wrong_phase]) }
    end

    it "is :wrong_phase for each movement order and a Retreat in an adjustment position" do
      orders = [O::Hold.new(power: :france, at: :par), O::Move.new(power: :france, at: :par, destination: L.new(province: :bur)),
                O::MoveViaConvoy.new(power: :france, at: :par, to: :bur), O::SupportHold.new(power: :france, at: :par, target: :pic),
                O::SupportMove.new(power: :france, at: :par, from: :pic, to: :bur), O::Convoy.new(power: :france, at: :par, from: :pic, to: :bur),
                O::Retreat.new(power: :france, at: :par, destination: L.new(province: :bur))]
      orders.each { |order| expect(verdict(france, order)).to eq([:wrong_phase]), order.class.to_s }
    end
  end

  describe "a disband in an adjustment position (Story 4)" do
    it "is legal for a unit of a power with disbands due (AC-4.1)" do
      expect(verdict(france, db(:france, :par))).to eq([])
      expect(verdict(france, db(:france, :pic))).to eq([])
    end

    it "gives the four reasons in the order of the table (AC-4.2)" do
      expect(ReasonsTable.row("Disband (adjustment)")).to eq(%i[no_such_unit foreign_unit no_disbands_due])
      expect(verdict(Board.position(Board.unit(:france, :army, "par")), db(:france, :par))).to eq([:wrong_phase])
      expect(verdict(france, db(:france, :gol))).to eq([:no_such_unit])
      expect(verdict(france, db(:germany, :par))).to eq([:foreign_unit])
      balanced = adjustment_board(units: [Board.unit(:france, :army, "par")], ownership: { par: :france })
      expect(verdict(balanced, db(:france, :par))).to eq([:no_disbands_due])
      # precedence: no unit before no disbands due, foreign before no disbands due
      expect(verdict(balanced, db(:france, :gol))).to eq([:no_such_unit])
      expect(verdict(balanced, db(:germany, :par))).to eq([:foreign_unit])
    end

    it "is judged as spec 036 says in a retreat position, and a unit of units is :no_such_unit there (AC-4.2)" do
      retreat = TA::Position.from_h(france.to_h.merge("phase" => "retreat"))
      expect(verdict(retreat, db(:france, :par))).to eq([:no_such_unit])
    end

    it "looks at one order only: the DATC 6.J.1 orders are each legal alone, the missing unit is not (AC-4.3)" do
      expect(verdict(france, db(:france, :pic))).to eq([])
      expect(verdict(france, db(:france, :par))).to eq([])
      expect(verdict(france, db(:france, :gol))).to eq([:no_such_unit])
    end
  end

  it "refuses a value that isn't an order of the nine classes, and a position that isn't a Position (AC-3.8)" do
    expect { TA.check(russia, nil) }.to raise_error(TA::InvalidInput, /nine/)
    expect { TA.check(russia, "build") }.to raise_error(TA::InvalidInput, /nine/)
    expect { TA.check(nil, bd(:russia, :mos, :army)) }.to raise_error(TA::InvalidInput, /position/)
  end
end
