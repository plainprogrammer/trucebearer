require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 049 Story 5 (D5, D10): what a reveal and a reopening do to flags, and what the reopening's record keeps.
RSpec.describe "Board flags across a reveal and a reopening", type: :model do
  include RulesHelpers
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let!(:england) { game.seats.find_by(power: "england") }
  let!(:france) { game.take_seat!("france").first }
  let(:first_phase) { game.phases.find_by(number: 1) }

  def reveal_first! = first_phase.reveal!

  it "writes nothing at a reveal: the flag is only no longer open, and the history reports it left open (AC-5.1)" do
    flag = game.flag_board!(france, 1, "x")

    reveal_first!

    expect(BoardFlag.count).to eq(1)
    expect(flag.reload.cleared_at).to be_nil
    expect(flag.reload).not_to be_open
    expect(game.board_flag_history.map(&:left_open?)).to eq([ true ])
    expect(BoardFlag.open_in(game.open_phase)).to be_empty
  end

  it "leaves the reopened phase's flags as they were: an open one is open again, an ended one stays ended (AC-5.2)" do
    open = game.flag_board!(france, 1, nil)
    ended = game.flag_board!(england, 1, nil)
    ended.end!("dismissed", Time.utc(2026, 12, 1, 20, 50))
    reveal_first!
    expect(open.reload).not_to be_open

    game.reopen_latest!(1)

    expect(open.reload).to be_open
    expect(open.cleared_at).to be_nil
    expect(ended.reload).to have_attributes(cleared_by: "dismissed", cleared_at: Time.utc(2026, 12, 1, 20, 50))
    expect(game.board_flag_history.map(&:left_open?)).to eq([ false, false ])
  end

  describe "a reopening that removes the next phase (AC-5.3)" do
    before do
      reveal_first!
      game.flag_board!(france, 2, "secret words")
      england_flag = game.flag_board!(england, 2, "other")
      england_flag.end!("dismissed", Time.utc(2026, 12, 1, 21, 5))
    end

    it "snapshots the flags without their notes, removes the rows and changes nothing else" do
      game.reopen_latest!(1)

      snapshot = Reopening.sole.discarded
      expect(snapshot["drift_flags"].map { |flag| flag["power"] }).to contain_exactly("england", "france")
      england_row = snapshot["drift_flags"].find { |flag| flag["power"] == "england" }
      expect(england_row).to include("ended_by" => "dismissed")
      expect(england_row["ended_at"]).to match(/\A2026-12-01T21:05:00/)
      france_row = snapshot["drift_flags"].find { |flag| flag["power"] == "france" }
      expect(france_row).to include("ended_at" => nil, "ended_by" => nil)
      expect(snapshot["drift_flags"].map(&:keys).flatten.uniq).to contain_exactly("power", "at", "ended_at", "ended_by")
      expect(snapshot.to_json).not_to include("secret words")
      expect(BoardFlag.count).to eq(0)
      expect(game.open_phase.number).to eq(1)
    end
  end

  it "reads a reopening row written before this feature, with no drift_flags key, and takes one for a game that is over (AC-5.3a)" do
    reveal_first!
    old = Reopening.new(phase: first_phase, results: first_phase.adjudication, position: first_phase.position, revealed_at: first_phase.revealed_at,
                        discarded: { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [] })
    old.save!(validate: false) # a row written before the key existed

    expect(Reopening.find(old.id).discarded).not_to have_key("drift_flags")
    expect(Reopening.new(phase: first_phase, results: first_phase.adjudication, position: first_phase.position, revealed_at: first_phase.revealed_at,
                         discarded: { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [], "drift_flags" => [] })).to be_valid
    expect(Reopening.new(phase: first_phase, results: first_phase.adjudication, position: first_phase.position, revealed_at: first_phase.revealed_at,
                         discarded: { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [] })).not_to be_valid
  end

  it "records an empty drift_flags list when a game that is over is reopened (AC-5.3a)" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :england ] })
    expect(game).to be_over

    game.reopen_latest!(game.history.last.number)

    expect(Reopening.sole.discarded["drift_flags"]).to eq([])
  end
end
