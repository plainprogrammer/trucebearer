require "rails_helper"
require_relative "../support/rules_helpers"

# What one viewer reads on the history page, who sees which entry, and the merge point a new kind of event joins by.
RSpec.describe GameHistory do
  include RulesHelpers
  include ActiveSupport::Testing::TimeHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let!(:france) { game.take_seat!("france").first }
  let(:instant) { Time.utc(2026, 12, 1, 12, 0, 0) }
  let(:add_army) { { "action" => "unit_added", "power" => "france", "type" => "army", "province" => "bur", "coast" => nil } }

  def seat_view = GameHistory.new(game, host: false)

  def host_view = GameHistory.new(game, host: true)

  def kinds(entries) = entries.map(&:kind)

  def phase(number) = game.phases.find_by(number: number)

  # A step-in, a reissue and a board change in phase 1, then phase 1 revealed; the same three in the open phase 2. One frozen instant.
  def play_two_phases!
    travel_to(instant) do
      StepIn.record!(phase: phase(1), seat: france)
      game.reissue_seat!(france)
      game.edit_position!(1, add_army)
      phase(1).reveal!
      StepIn.record!(phase: phase(2), seat: france)
      game.reissue_seat!(france)
      game.edit_position!(2, add_army.merge("province" => "gas"))
    end
  end

  describe "a seat's view" do
    before { play_two_phases! }

    it "lists the revealed phase's events oldest first in the kind order, and nothing of the open phase" do
      item = seat_view.timeline.first

      expect(item.phase.number).to eq(1)
      expect(kinds(item.entries)).to eq(%i[reissue step_in position_edit])
      expect(seat_view.timeline.size).to eq(1)
      expect(kinds(seat_view.entries)).to eq(%i[reissue step_in position_edit])
      expect(seat_view.open_block).to be_empty
    end

    it "holds no reveal among the events: the reveal is the timeline's row" do
      expect(kinds(seat_view.entries)).not_to include(:reveal)
      expect(seat_view.timeline.map { |row| row.phase.number }).to eq([ 1 ])
    end

    it "is empty only when there is nothing in the timeline" do
      fresh = Game.start!(host: host_account, power: "england").game

      expect(GameHistory.new(fresh, host: false)).to be_empty
      expect(seat_view).not_to be_empty
    end
  end

  describe "the host's view" do
    before { play_two_phases! }

    it "puts the open phase's events in its own block and keeps them out of the timeline" do
      expect(kinds(host_view.open_block)).to eq(%i[reissue step_in position_edit])
      expect(host_view.open_block.map { |entry| entry.phase.number }.uniq).to eq([ 2 ])
      expect(kinds(host_view.timeline.first.entries)).to eq(%i[reissue step_in position_edit])
      expect(host_view.timeline.map { |row| row.phase.number }).to eq([ 1 ])
    end

    it "is not empty for a game with only an event in the open phase" do
      fresh = Game.start!(host: host_account, power: "england").game
      fresh.reissue_seat!(fresh.take_seat!("germany").first)

      expect(GameHistory.new(fresh, host: true)).not_to be_empty
      expect(GameHistory.new(fresh, host: false)).to be_empty
    end
  end

  describe "the timeline" do
    it "lists the revealed phases newest first, each with its events, and never an open phase" do
      travel_to(instant) { phase(1).reveal! }
      travel_to(instant + 1.minute) { phase(2).reveal! }

      expect(seat_view.timeline.map { |row| row.phase.number }).to eq([ 2, 1 ])
      expect(host_view.timeline.map { |row| row.phase.number }).to eq([ 2, 1 ])
      expect(seat_view.timeline.flat_map(&:entries)).to be_empty
    end

    it "orders events by time first, and a later phase's rows never sort before an earlier phase's" do
      travel_to(instant) { StepIn.record!(phase: phase(1), seat: france) }
      travel_to(instant + 1.minute) { phase(1).reveal! }
      travel_to(instant + 2.minutes) { StepIn.record!(phase: phase(2), seat: france) }
      travel_to(instant + 3.minutes) { phase(2).reveal! }

      expect(seat_view.timeline.map { |row| [ row.phase.number, kinds(row.entries) ] }).to eq([ [ 2, [ :step_in ] ], [ 1, [ :step_in ] ] ])
    end
  end

  describe "a reopening" do
    before do
      play_two_phases!
      travel_to(instant + 1.minute) { game.reopen_latest!(1) }
    end

    it "sits in the host's open-phase block while its phase is open, and shows a seat nothing" do
      expect(host_view.timeline).to be_empty
      expect(kinds(host_view.open_block)).to eq(%i[reissue step_in position_edit reopening])
      expect(host_view.open_block.map { |entry| entry.phase.number }.uniq).to eq([ 1 ])
      expect(seat_view.timeline).to be_empty
      expect(seat_view.entries).to be_empty
    end

    it "goes under its phase once the phase is revealed again, for a seat as well, and its phase is in the timeline once" do
      travel_to(instant + 2.minutes) { phase(1).reveal! }

      row = seat_view.timeline.first
      expect(seat_view.timeline.map { |item| item.phase.number }).to eq([ 1 ])
      expect(kinds(row.entries)).to eq(%i[reissue step_in position_edit reopening])
      expect(row.entries.last.ordinal).to eq(1)
      expect(seat_view.open_block).to be_empty
    end

    it "lists a reopening for each reopening, oldest first, each with its own ordinal" do
      travel_to(instant + 2.minutes) { phase(1).reveal! }
      travel_to(instant + 3.minutes) { game.reopen_latest!(1) }
      travel_to(instant + 4.minutes) { phase(1).reveal! }

      reopenings = seat_view.timeline.first.entries.select { |entry| entry.kind == :reopening }
      expect(reopenings.map(&:ordinal)).to eq([ 1, 2 ])
    end
  end

  describe "a draw" do
    before do
      travel_to(instant) { phase(1).reveal! }
      travel_to(instant + 1.minute) { @draw = game.declare_draw!(1) }
    end

    it "is the standing draw, shown first and outside any phase, for a seat and the host" do
      [ seat_view, host_view ].each do |view|
        expect(view.standing_draw).to eq(@draw)
        expect(kinds(view.entries)).to be_empty
        expect(view.timeline.flat_map(&:entries)).to be_empty
        expect(view.open_block).to be_empty
        expect(view).not_to be_empty
      end
    end

    it "is listed once under its phase when withdrawn, after the phase is revealed again, in the order draw, reopening" do
      travel_to(instant + 2.minutes) { game.reopen_latest!(1) }
      travel_to(instant + 2.minutes) { phase(1).reveal! }

      expect(seat_view.standing_draw).to be_nil
      expect(kinds(seat_view.timeline.first.entries)).to eq(%i[draw reopening])
      expect(seat_view.timeline.first.entries.first).to be_withdrawn
    end

    it "is in the host's open-phase block, not a seat's, while its phase is open again" do
      travel_to(instant + 2.minutes) { game.reopen_latest!(1) }

      expect(kinds(host_view.open_block)).to eq(%i[draw reopening])
      expect(seat_view.entries).to be_empty
    end
  end

  describe "the merge point" do
    let(:flag) do
      Data.define(:kind, :created_at, :phase, :id, :host_only) do
        def host_only? = host_only
      end
    end

    before { travel_to(instant) { phase(1).reveal! } }

    it "lets a new source join through the three additions, and hides a host-only entry from a seat" do
      entries = [ flag.new(kind: :flag, created_at: instant, phase: game.history.first, id: 1, host_only: false),
                  flag.new(kind: :flag, created_at: instant, phase: game.history.first, id: 2, host_only: true) ]
      stub_const("Game::HISTORY_SOURCES", Game::HISTORY_SOURCES + [ :flag_entries ])
      stub_const("Game::SEAT_HISTORY_ORDER", Game::SEAT_HISTORY_ORDER.merge(flag: 9)) # its own place, so no tie decides the order
      Game.class_eval { define_method(:flag_entries) { entries } }
      begin
        expect(GameHistory.new(game, host: false).timeline.last.entries.map(&:id)).to eq([ 1 ]) # a seat gets the first only
        expect(GameHistory.new(game, host: true).timeline.last.entries.map(&:id)).to eq([ 1, 2 ])
      ensure
        Game.class_eval { remove_method(:flag_entries) }
      end
    end

    it "lists the readers of the kinds and their order, the board flag between the step-in and the position edit" do
      expect(Game::HISTORY_SOURCES).to eq(%i[reissue_history step_in_history board_flag_history position_edit_history reveal_entries reopening_entries draw_entries])
      expect(Game::SEAT_HISTORY_ORDER).to eq(reissue: 0, step_in: 1, board_flag: 2, position_edit: 3, reveal: 4, reopening: 5, draw: 5)
    end
  end

  describe "a draw, its withdrawal and a second draw at one instant" do
    it "reads draw, reopening, draw under the phase, and the second draw stands" do
      travel_to(instant) do
        phase(1).reveal!
        game.declare_draw!(1)
        game.reopen_latest!(1)
        phase(1).reveal!
        @second = game.declare_draw!(1)
      end

      expect(kinds(game.history_entries.reject { |entry| entry.kind == :reveal })).to eq(%i[draw reopening draw])
      expect(game.draw).to eq(@second)
      expect(seat_view.standing_draw).to eq(@second)
      expect(kinds(seat_view.timeline.first.entries)).to eq(%i[draw reopening])
    end
  end

  describe "the entries' shape" do
    it "answers host_only? with false for every existing kind" do
      play_two_phases!
      travel_to(instant + 1.minute) { game.reopen_latest!(1) }
      travel_to(instant + 2.minutes) { phase(1).reveal! }
      travel_to(instant + 3.minutes) { game.declare_draw!(1) }

      expect(game.history_entries.map(&:kind).uniq).to match_array(%i[reissue step_in position_edit reveal reopening draw])
      expect(game.history_entries.map(&:host_only?).uniq).to eq([ false ])
      expect(game.host_history).to eq(game.history_entries)
    end
  end

  describe "the reopened block of a retired game" do
    before do
      travel_to(instant) { game.flag_board!(france, 1, "Belgium") }
      travel_to(instant + 1.minute) { phase(1).reveal! }
      travel_to(instant + 2.minutes) { game.reopen_latest!(1) }
    end

    it "is empty for the host and while the game goes on, and counts for a seat once retired" do
      expect([ seat_view.reopened_block, host_view.reopened_block ]).to all(be_empty)

      game.retire!

      expect(host_view.reopened_block).to be_empty
      expect(kinds(seat_view.reopened_block)).to eq(%i[board_flag reopening])
      expect(seat_view).not_to be_empty
    end

    it "gives a flag entry as of a moment only an ending that came before it" do
      travel_to(instant + 3.minutes) { game.dismiss_board_flag!(1, BoardFlag.sole.id) }
      row = BoardFlag.sole

      plain = Game::BoardFlagEntry.new(row)
      earlier = Game::BoardFlagEntry.new(flag: row, as_of: instant + 1.minute)
      later = Game::BoardFlagEntry.new(flag: row, as_of: instant + 4.minutes)

      expect([ plain.cleared_by, later.cleared_by ]).to all(eq("dismissed"))
      expect([ earlier.cleared_at, earlier.cleared_by ]).to all(be_nil)
      expect([ plain.left_open?, earlier.left_open?, later.left_open? ]).to eq([ false, true, false ])
    end
  end
end
