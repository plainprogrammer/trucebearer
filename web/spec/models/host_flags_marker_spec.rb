require "rails_helper"
require_relative "../support/results_fixtures"

# The host-flag stream's two reads of a game: who its host account is, and which flags a host page would show now
# (docs/behavior/live-updates.md, "The host-flag stream").
RSpec.describe "Game#hosted_by? and Game#open_flag_marker" do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "germany").game }
  let!(:france) { game.take_seat!("france").first }
  let!(:england) { game.take_seat!("england").first }

  describe "#hosted_by?" do
    it "is true only for the game's host account" do
      expect(game.hosted_by?(host_account.id)).to be(true)
      expect(game.hosted_by?(make_account(email: "other@example.org").id)).to be(false)
    end

    it "is false for no account, and for every account when the game has no host account" do
      expect(game.hosted_by?(nil)).to be(false)

      legacy = legacy_game.game
      expect(legacy.host_account_id).to be_nil
      expect([ nil, host_account.id ].map { |id| legacy.hosted_by?(id) }).to eq([ false, false ])
    end
  end

  describe ".flag_marker" do
    it "is the one format of a marker: 0 for no ids, else the ids ascending joined by a hyphen" do
      expect(Game.flag_marker([])).to eq("0")
      expect(Game.flag_marker([ 12, 3, 7 ])).to eq("3-7-12")
    end
  end

  describe "#open_flag_marker" do
    it "is 0 when no flag is open" do
      expect(game.open_flag_marker).to eq("0")
    end

    it "lists the ids of the open flags in ascending order, joined by a hyphen" do
      second = game.flag_board!(england, 1, nil)
      first_by_seat = game.flag_board!(france, 1, "x")

      expect(game.open_flag_marker).to eq([ second.id, first_by_seat.id ].sort.join("-"))
      expect(game.open_flag_marker).to match(/\A[1-9]\d*-[1-9]\d*\z/)
    end

    it "leaves out a flag that has ended, however it ended" do
      dismissed = game.flag_board!(france, 1, nil)
      game.dismiss_board_flag!(1, dismissed.id)
      edited = game.flag_board!(england, 1, nil)
      game.edit_position!(1, { "action" => "unit_added", "power" => "england", "type" => "army", "province" => "wal", "coast" => nil })

      expect([ dismissed.reload.cleared_by, edited.reload.cleared_by ]).to eq(%w[dismissed edit])
      expect(game.open_flag_marker).to eq("0")
    end

    it "leaves out a flag of a revealed phase" do
      game.flag_board!(france, 1, nil)
      game.current_phase.reveal!

      expect(game.open_flag_marker).to eq("0")
    end

    it "is nil for a game with no open phase, which no page's marker equals" do
      game.flag_board!(france, 1, nil)
      centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

      expect(game.reload.open_flag_marker).to be_nil
    end
  end
end
