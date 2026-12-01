require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 050 D7 (amended for #175): the final standings of a game ended by a draw. A draw declared during a fall retreat phase counts the centers as the
# gem's change of ownership at the end of the fall gives them, which that phase's stored position does not hold yet. Any other phase is read as stored.
RSpec.describe Game, "#standings after a draw" do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "germany").game }

  # Phase 1 is revealed with no orders, so phase 2 is the open phase; its position is replaced by `position` (a host's board edit would do the same) and the
  # host declares a draw after phase 1.
  def draw_in!(position)
    game.open_phase.reveal!
    game.open_phase.update_columns(position: position)
    game.declare_draw!(1)
  end

  def centers_of(power) = game.standings.find { |row| row.power == power }.centers

  # Germany's army holds HOL, an unowned center, and nothing else is owned. In a retreat phase it has dislodged France's army there (only a retreat
  # position can hold a dislodged unit).
  def position_after(season:, phase:)
    dislodged = phase == "retreat" ? [ [ :france, :army, :hol, :kie ] ] : []
    rules_position(units: [ [ :germany, :army, :hol ] ], dislodged: dislodged, season: season, phase: phase)
  end

  it "counts a center captured in the fall whose retreat phase the draw ends (#175)" do
    draw_in!(position_after(season: "fall", phase: "retreat"))

    expect(centers_of("germany")).to eq(1)
  end

  it "gives a dislodged unit no capture and no unit in the standings (interface.md, Ownership after a fall)" do
    draw_in!(position_after(season: "fall", phase: "retreat"))

    france = game.standings.find { |row| row.power == "france" }
    expect([ france.centers, france.units ]).to eq([ 0, 0 ])
    expect(game.standings.find { |row| row.power == "germany" }.units).to eq(1)
  end

  it "leaves a spring retreat phase as it is stored, the gem changing no ownership in spring" do
    draw_in!(position_after(season: "spring", phase: "retreat"))

    expect(centers_of("germany")).to eq(0)
  end

  it "leaves a winter adjustment phase as it is stored: the change of ownership happened when the phase opened" do
    draw_in!(position_after(season: "fall", phase: "adjustment"))

    expect(centers_of("germany")).to eq(0)
  end

  it "leaves a spring movement phase as it is stored" do
    draw_in!(position_after(season: "spring", phase: "movement"))

    expect(centers_of("germany")).to eq(0)
  end

  it "leaves a fall movement phase as it is stored: the fall has not been played, so nothing is captured yet" do
    draw_in!(position_after(season: "fall", phase: "movement"))

    expect(centers_of("germany")).to eq(0)
  end
end
