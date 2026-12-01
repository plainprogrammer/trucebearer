require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 049 D3, D7: Game#flag_board! runs under the phase lock and answers a stale or repeated flag without writing.
RSpec.describe "Game#flag_board!" do
  include ResultsFixtures

  let(:game) { Game.start!(power: "france").game }
  let(:seat) { game.seats.first }

  it "writes one open row for the seat and the open phase (AC-2.1)" do
    flag = game.flag_board!(seat, 1, "My fleet is in Gascony")

    expect(flag).to have_attributes(note: "My fleet is in Gascony", cleared_at: nil, phase: game.current_phase, seat: seat)
  end

  it "refuses a second open flag with the first row, and writes nothing (AC-2.4)" do
    first = game.flag_board!(seat, 1, nil)

    expect { game.flag_board!(seat, 1, "again") }.to raise_error(Game::AlreadyFlagged) { |error| expect(error.flag).to eq(first) }
    expect(BoardFlag.count).to eq(1)
  end

  it "takes a new flag once the first has ended (AC-2.4)" do
    game.flag_board!(seat, 1, nil).end!("dismissed", Time.current)

    expect { game.flag_board!(seat, 1, nil) }.to change(BoardFlag, :count).by(1)
  end

  it "says Gone for a number above the open phase, Revealed for a revealed one, Over for a game with no open phase (AC-2.5)" do
    expect { game.flag_board!(seat, 2, nil) }.to raise_error(Phase::Gone)

    game.current_phase.reveal!
    expect { game.flag_board!(seat, 1, nil) }.to raise_error(Phase::Revealed)
    expect(BoardFlag.count).to eq(0)

    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    expect { game.flag_board!(seat, 2, nil) }.to raise_error(Game::Over)
  end

  it "answers an index violation as the refusal with the first row, never a 500 (AC-2.8, AC-2.11)" do
    first = BoardFlag.create!(phase: game.current_phase, seat: seat)
    calls = 0
    allow(BoardFlag).to receive(:where).and_wrap_original do |original, *args, **kwargs|
      (calls += 1) == 1 ? BoardFlag.none : original.call(*args, **kwargs) # the pre-insert lookup sees nothing; the index then raises
    end

    expect { game.flag_board!(seat, 1, "again") }.to raise_error(Game::AlreadyFlagged) { |error| expect(error.flag).to eq(first) }
    expect(BoardFlag.count).to eq(1)
  end
end
