require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

RSpec::Matchers.define_negated_matcher :not_change, :change

# The state of a retired game (docs/behavior/phase-lifecycle.md, "Retiring a game").
RSpec.describe "Retiring a game" do
  include ActiveSupport::Testing::TimeHelpers
  include RulesHelpers
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }

  it "retire! stores the time once and closes joining" do
    freeze_time do
      expect(game.retire!).to be(true)
      expect(game.reload).to be_retired
      expect([ game.retired_at, game.joining_closed_at ]).to eq([ Time.current, Time.current ])
    end
  end

  it "a second retire! writes nothing" do
    game.retire!
    before = game.reload.attributes
    travel(1.hour) { expect(Game.find(game.id).retire!).to be(false) }
    expect(game.reload.attributes).to eq(before)
  end

  it "retire! keeps an earlier closing time" do
    travel_to(1.day.ago) { game.close_joining! }
    closed = game.reload.joining_closed_at
    game.retire!
    expect(game.reload.joining_closed_at).to eq(closed)
  end

  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

  def refreshes = ActionCable.server.pubsub.broadcasts("results:#{game.public_id}")

  def seats = %w[england france].map { |power| game.seats.find_by(power: power) || game.take_seat!(power).first }

  def reveal_first!
    england, france = seats
    england.save_orders!(game.open_phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    france.save_orders!(game.open_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })
    game.open_phase.reveal!
  end

  # A game in each stage a host can retire it from that still has an unrevealed phase.
  def unfinished(stage)
    case stage
    when :never_revealed then seats
    when :open then reveal_first!
    when :reopened
      reveal_first!
      game.reopen_latest!(1)
    end
  end

  %i[never_revealed open reopened].each do |stage|
    it "a retired game (#{stage}) has no phase open for play and is over" do
      unfinished(stage)
      unrevealed = game.phases.last
      expect(game.open_phase).to eq(unrevealed)

      game.retire!

      expect(game.open_phase).to be_nil
      expect(Game.find(game.id)).to be_over.and be_retired
      expect(game).not_to be_finished
      expect(game.current_phase).to eq(unrevealed)
      expect(unrevealed.reload).to be_open
    end

    it "a retired game (#{stage}) offers no reopening, no draw and no marker, and names no ending" do
      unfinished(stage)
      game.retire!
      game.reload

      expect([ game.reopenable_phase, game.declarable_phase, game.open_flag_marker, game.seat_status_message, game.reopen_preview ]).to all(be_nil)
      expect(game.draw_refusal(game.history.last&.number.to_i)).to eq(:over)
      expect([ game.victory, game.standings, game.draw ]).to all(be_nil)
      expect(game.adjustment_skipped?).to be(false)
    end
  end

  it "no longer says an adjustment phase was skipped" do
    2.times { game.open_phase.reveal! }
    expect(game.adjustment_skipped?).to be(true) # so the false below would notice

    game.retire!

    expect(game.reload.adjustment_skipped?).to be(false)
  end

  it "retiring removes nothing" do
    england, france = seats
    phase = game.open_phase
    england.save_orders!(phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    StepIn.record!(phase: phase, seat: france)
    game.reissue_seat!(france)
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "germany" })
    game.flag_board!(england, 1, "Belgium")
    counts = -> { [ Phase, SavedOrder, Submission, StepIn, Reissue, PositionEdit, BoardFlag, Seat ].map(&:count) }

    expect { game.retire! }.to not_change(&counts).and not_change { phase.reload.attributes }
  end

  it "a won game keeps how it ended" do
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    before = [ game.victory, game.standings ]

    game.retire!

    expect(Game.find(game.id)).to be_finished.and be_retired
    expect([ Game.find(game.id).victory, Game.find(game.id).standings ]).to eq(before)
    expect(before.first.power).to eq("germany")
  end

  it "a drawn game keeps how it ended" do
    reveal_first!
    game.declare_draw!(1)
    before = Game.find(game.id).standings

    game.retire!

    expect(Game.find(game.id)).to be_finished
    expect(Game.find(game.id).draw).to be_present
    expect(Game.find(game.id).standings).to eq(before).and be_present
  end

  it "a stale object cannot move the closing time" do
    stale = Game.find(game.id)
    game.retire!
    closed = game.reload.joining_closed_at

    travel(1.hour) { stale.close_joining! }

    expect(game.reload.joining_closed_at).to eq(closed)
  end

  it "retire! sends one content-free refresh, and none on a second call" do
    game
    before = refreshes.size

    game.retire!
    game.retire!

    expect(refreshes.size).to eq(before + 1)
    expect(JSON.parse(refreshes.last)).to eq(game.refresh_message)
  end

  it "retire! keeps the retirement when the cable fails, with one warning" do
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(IOError, "secret words")
    expect(Rails.logger).to receive(:warn).with("results broadcast failed: IOError")

    expect(game.retire!).to be(true)
    expect(game.reload).to be_retired
  end
end
