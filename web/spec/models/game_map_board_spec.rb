require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Which board the map shows: the open phase's, or else the one the game ended on (docs/architecture.md, "Reference map").
RSpec.describe Game, "#map_board" do
  include RulesHelpers
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "germany").game }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers) }

  def board = Game.find(game.id).map_board

  def reopen!(number) = game.reopen_latest!(number)

  # Phase 1 is revealed with no orders, so phase 2 is the open phase; its position is replaced, as a host's board edit would.
  def open_with!(position)
    game.open_phase.reveal!
    game.open_phase.update_columns(position: position)
  end

  def spring_retreat
    rules_position(phase: "retreat", units: [ [ :germany, :army, :hol ] ], dislodged: [ [ :france, :army, :hol, :kie ] ])
  end

  def held(position, power)
    hash = position.to_h
    [ hash["ownership"].count { |_, owner| owner == power }, hash["units"].count { |unit| unit["power"] == power } ]
  end

  def standing(power) = Game.find(game.id).standings.find { |row| row.power == power }.then { |row| [ row.centers, row.units ] }

  it "is the open phase's board, with a host's edit of it" do
    game.edit_position!(1, { "action" => "owner_set", "center" => "par", "to" => "germany" })

    expect([ board.final, board.phase.number ]).to eq([ false, 1 ])
    expect(board.position.ownership.transform_keys(&:to_s).fetch("par").to_s).to eq("germany")
  end

  it "keeps the dislodged units of an open retreat phase" do
    open_with!(spring_retreat)

    expect([ board.final, board.position.dislodged_units.size ]).to eq([ false, 1 ])
  end

  it "is the board the standings count after a solo victory" do
    reveal_position!(game, units: [ [ :germany, :army, :mun ] ], orders: [], season: "fall", phase: "retreat",
                           ownership: centers.to_h { |center| [ center, :germany ] })

    expect([ board.final, board.phase.revealed_at.present? ]).to eq([ true, true ])
    expect(held(board.position, "germany")).to eq(standing("germany"))
    expect(standing("germany").first).to eq(RulesEngine.victory_centers)
    expect(board.position.dislodged_units).to be_empty
  end

  it "has no dislodged units after a draw in a retreat phase, and counts as the standings do" do
    open_with!(spring_retreat)
    game.declare_draw!(1)

    expect([ board.final, board.position.dislodged_units ]).to eq([ true, [] ])
    expect(held(board.position, "france")).to eq(standing("france"))
    expect(held(board.position, "germany")).to eq(standing("germany"))
  end

  def owner(position, center) = position.to_h.fetch("ownership")[center.to_s]

  it "counts a center taken in the fall whose move won the game" do
    last = centers.last
    reveal_position!(game, units: [ [ :germany, :army, last ] ], orders: [], season: "fall", phase: "retreat",
                           ownership: (centers - [ last ]).to_h { |center| [ center, :germany ] })

    expect(owner(game.phases.find_by(number: 1).position, last)).to be_nil # the control: the revealed board does not have it
    expect(owner(board.position, last)).to eq("germany")
    expect(standing("germany").first).to eq(RulesEngine.victory_centers)
  end

  it "counts the fall's captures after a draw in a fall retreat phase" do
    open_with!(rules_position(season: "fall", phase: "retreat", units: [ %i[germany army bel] ], ownership: { "bel" => "france" },
                              dislodged: [ %i[france army bel ruh] ]))
    game.declare_draw!(1)

    expect(owner(board.position, "bel")).to eq("germany")
    expect(held(board.position, "germany")).to eq(standing("germany"))
  end

  it "is the unrevealed phase's board after a retirement, dislodged units included" do
    open_with!(spring_retreat)
    game.retire!

    expect([ board.final, board.position.to_h ]).to eq([ true, spring_retreat.to_h ])
  end

  it "is a reopened phase's board after a retirement" do
    open_with!(spring_retreat)
    reopen!(1)
    reopened = game.phases.find_by(number: 1).position.to_h
    game.retire!

    expect([ board.final, board.phase.number, board.position.to_h ]).to eq([ true, 1, reopened ])
  end

  it "keeps the standings' board when a won game is then retired" do
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    before = board.position.to_h
    game.retire!

    expect(board.position.to_h).to eq(before)
  end
end
