# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.retreat_options: where a dislodged unit may retreat (Stories 1 and 2 of spec 036).
# The first example of docs/interface.md `## Retreats` is the first spec of the feature.
RSpec.describe "TA.retreat_options" do
  # The movement phase of 6.H.11: France's army in Gascony takes Marseilles by convoy.
  let(:after_movement) do
    units = [u(:france, :army, "gas"), u(:france, :army, "bur"), u(:france, :fleet, "mao"),
             u(:france, :fleet, "wes"), u(:france, :fleet, "gol"), u(:italy, :army, "mar")]
    orders = [mvc(:france, :gas, :mar), sm(:france, :bur, :gas, :mar), cv(:france, :mao, :gas, :mar),
              cv(:france, :wes, :gas, :mar), cv(:france, :gol, :gas, :mar)]
    run(units, orders).position
  end

  # A position with Italy's army in Marseilles dislodged from Gascony (no convoy).
  let(:base_units) { [u(:france, :army, "mar"), u(:france, :army, "bur")] }

  def options(position, unit) = TA.retreat_options(position, unit)

  it "offers the origin of a convoyed attack, with the other open neighbors (AC-1.1)" do
    expect(options(after_movement, u(:italy, :army, "mar"))).to eq(locations("gas", "pie", "spa"))
  end

  it "gives locations with no coast for an army (AC-2.1)" do
    position = retreat_board(units: base_units, dislodged: [dislodged_unit(:italy, :army, "mar", :gas)])
    expect(options(position, u(:italy, :army, "mar"))).to eq(locations("pie", "spa"))
  end

  it "gives one location for each coast a fleet reaches, none without a coast (AC-2.1)" do
    position = retreat_board(units: [u(:france, :fleet, "mao")], dislodged: [dislodged_unit(:england, :fleet, "por", :mao)])
    expect(options(position, u(:england, :fleet, "por"))).to eq(locations("spa/nc", "spa/sc"))
  end

  it "closes the province the attack came from, with both coasts, unless it was by convoy (AC-2.2)" do
    from_bul = retreat_board(units: [u(:russia, :fleet, "con"), u(:russia, :fleet, "bla")],
                             dislodged: [dislodged_unit(:turkey, :fleet, "con", :bul)])
    expect(options(from_bul, u(:turkey, :fleet, "con"))).to eq(locations("aeg", "ank", "smy")) # 6.H.15
    ankara = retreat_board(units: [u(:russia, :fleet, "ank"), u(:russia, :fleet, "con")],
                           dislodged: [dislodged_unit(:turkey, :fleet, "ank", :bla)])
    expect(options(ankara, u(:turkey, :fleet, "ank"))).to eq(locations("arm")) # 6.H.5
  end

  it "closes a standoff province, with both coasts (AC-2.3)" do
    position = retreat_board(units: [u(:france, :fleet, "gas"), u(:france, :fleet, "mao"), u(:italy, :fleet, "tun"), u(:italy, :fleet, "wes")],
                             dislodged: [dislodged_unit(:france, :fleet, "mar", :gol)], standoffs: [:spa])
    expect(options(position, u(:france, :fleet, "mar"))).to eq(locations("pie"))
  end

  it "closes a province where a unit stands (AC-2.4)" do
    position = retreat_board(units: [u(:germany, :army, "ber"), u(:germany, :army, "sil")],
                             dislodged: [dislodged_unit(:russia, :army, "pru", :war)])
    expect(options(position, u(:russia, :army, "pru"))).to eq(locations("lvn"))
  end

  it "opens a province that the dislodged unit's own attack left empty (AC-2.4, 6.H.9)" do
    position = retreat_board(units: [u(:england, :fleet, "kie"), u(:england, :fleet, "den"), u(:germany, :army, "pru"), u(:germany, :army, "sil")],
                             dislodged: [dislodged_unit(:germany, :fleet, "kie", :hel)])
    expect(options(position, u(:germany, :fleet, "kie"))).to eq(locations("bal", "ber", "hol"))
  end

  it "offers a fleet only the places it reaches from its own coast (AC-2.5)" do
    position = retreat_board(units: [u(:russia, :fleet, "bla")], dislodged: [dislodged_unit(:turkey, :fleet, "bul/ec", :con)])
    expect(options(position, u(:turkey, :fleet, "bul/ec"))).to eq(locations("rum"))
  end

  it "is empty for anything that isn't a dislodged unit of a retreat position (AC-2.6)" do
    position = retreat_board(units: base_units + [u(:italy, :fleet, "gol")], dislodged: [dislodged_unit(:italy, :army, "mar", :gas)])
    movement = Board.position(u(:italy, :army, "mar"))
    expect(options(movement, u(:italy, :army, "mar"))).to eq([])
    expect(options(position, u(:france, :army, "bur"))).to eq([])    # on the board, not dislodged
    expect(options(position, u(:italy, :army, "vie"))).to eq([])     # not on the board
    expect(options(position, u(:italy, :fleet, "mar"))).to eq([])    # another type
    fleet = retreat_board(units: [], dislodged: [dislodged_unit(:russia, :fleet, "stp/sc", :fin)])
    expect(options(fleet, u(:russia, :fleet, "stp/nc"))).to eq([])   # the other coast
    adjustment = TA::Position.from_h(position.to_h.merge("phase" => "adjustment"))
    expect(options(adjustment, u(:italy, :army, "mar"))).to eq([])
  end

  it "raises for an argument of the wrong class, and names it (AC-2.7)" do
    position = retreat_board(units: [], dislodged: [])
    expect { TA.retreat_options(nil, u(:italy, :army, "mar")) }.to raise_error(TA::InvalidInput, /nil/)
    [nil, :mar, { "power" => "italy" }, rt(:italy, :mar, "gas")].each do |bad|
      expect { TA.retreat_options(position, bad) }.to raise_error(TA::InvalidInput, /#{Regexp.escape(bad.inspect)}/)
    end
  end
end
