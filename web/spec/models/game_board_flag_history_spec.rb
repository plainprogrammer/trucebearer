require "rails_helper"

# Spec 049 D11, Story 6: the reader #50 builds its history page from.
RSpec.describe "Game#board_flag_history" do
  let(:game) { Game.start!(host: host_account, power: "england").game }
  let!(:england) { game.seats.find_by(power: "england") }
  let!(:france) { game.take_seat!("france").first }

  it "returns every flag oldest first, in the shape #50 reads, with no note (AC-6.3)" do
    first = game.flag_board!(france, 1, "never shown")
    second = game.flag_board!(england, 1, "nor this")
    second.end!("dismissed", Time.utc(2026, 12, 1, 22, 0))

    entries = game.board_flag_history

    expect(entries.map(&:id)).to eq([ first.id, second.id ])
    entry = entries.first
    expect(entry).to have_attributes(kind: :board_flag, power: "france", phase: game.current_phase, note: nil, host_only?: false, left_open?: false,
                                     cleared_at: nil, cleared_by: nil)
    expect(entry.created_at).to eq(first.created_at)
    expect(entries.last).to have_attributes(power: "england", cleared_by: "dismissed", cleared_at: Time.utc(2026, 12, 1, 22, 0))
  end

  it "never selects the note column, so reading it from the row would raise (AC-6.3)" do
    game.flag_board!(france, 1, "never shown")

    entry = game.board_flag_history.first

    expect { entry.flag.note }.to raise_error(ActiveModel::MissingAttributeError)
    expect(entry.note).to be_nil
  end

  it "spans every phase of the game and reports a flag left open in a revealed phase (AC-6.3)" do
    game.flag_board!(france, 1, nil)
    game.current_phase.reveal!
    game.flag_board!(england, 2, nil)

    expect(game.board_flag_history.map { |entry| [ entry.phase.number, entry.left_open? ] }).to eq([ [ 1, true ], [ 2, false ] ])
  end

  it "is not part of the seat history, and is the history's own source with no note (AC-6.4, spec 050 D4)" do
    game.flag_board!(france, 1, nil)

    expect(game.seat_history).to be_empty
    expect(game.host_history.map(&:kind)).to eq([ :board_flag ])
    expect(game.host_history.first.note).to be_nil
  end

  it "reads no saved order and no submitted state (AC-6.5)" do
    game.flag_board!(france, 1, nil)
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      game.board_flag_history.each { |entry| [ entry.power, entry.left_open?, entry.note ] }
    end

    expect(queries).not_to be_empty
    expect(queries.grep(/saved_orders|submissions/)).to be_empty
  end
end
