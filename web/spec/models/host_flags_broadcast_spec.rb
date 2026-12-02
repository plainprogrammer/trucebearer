require "rails_helper"
require_relative "../support/results_fixtures"

# The host-flag stream hears of a flag only when the set of open flags changes: one content-free refresh after the commit
# (docs/behavior/live-updates.md, "The host-flag stream").
RSpec.describe "The host-flag broadcast" do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "germany").game }
  let!(:france) { game.take_seat!("france").first }
  let!(:england) { game.take_seat!("england").first }

  def sent(game = self.game) = ActionCable.server.pubsub.broadcasts("host_flags:#{game.public_id}")

  def add(power, province) = { "action" => "unit_added", "power" => power, "type" => "army", "province" => province, "coast" => nil }

  it "sends exactly one refresh for a flag, to the game's own host-flags stream, and nothing else is on any stream for it" do
    statuses = ActionCable.server.pubsub.broadcasts("seat_status:#{game.public_id}").size # the two joins sent theirs

    game.flag_board!(france, 1, "My fleet is in Gascony")

    expect(sent.map { |message| JSON.parse(message) }).to eq([ %(<turbo-stream action="refresh"></turbo-stream>) ])
    expect(sent(Game.start!(host: host_account, power: "england").game)).to be_empty
    expect(ActionCable.server.pubsub.broadcasts("results:#{game.public_id}")).to be_empty
    expect(ActionCable.server.pubsub.broadcasts("seat_status:#{game.public_id}").size).to eq(statuses)
  end

  it "sends the same bytes whatever the note, the power or the number of flags" do
    game.flag_board!(france, 1, "zz-note-zz")
    game.flag_board!(england, 1, nil)

    expect(sent.uniq.size).to eq(1)
    expect(JSON.parse(sent.first)).not_to match(/zz|france|england|\d/i)
  end

  it "sends nothing for a repeat flag, a flag on a phase that was taken back or revealed, or a flag in an over game" do
    game.flag_board!(france, 1, nil)
    expect { game.flag_board!(france, 1, "again") }.to raise_error(Game::AlreadyFlagged)
    expect { game.flag_board!(england, 2, nil) }.to raise_error(Phase::Gone)
    game.current_phase.reveal!
    expect { game.flag_board!(england, 1, nil) }.to raise_error(Phase::Revealed)
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    expect { game.flag_board!(england, 3, nil) }.to raise_error(Game::Over)

    expect(sent.size).to eq(1) # the first flag only
  end

  it "sends one refresh for a dismissal that ended a flag, and none for a flag that was already cleared or a stale number" do
    flag = game.flag_board!(france, 1, nil)
    expect { game.dismiss_board_flag!(1, flag.id) }.to change { sent.size }.by(1)

    expect(game.dismiss_board_flag!(1, flag.id)).to be_nil # already cleared
    expect(game.dismiss_board_flag!(1, flag.id + 100)).to be_nil # no such flag
    expect { game.dismiss_board_flag!(2, flag.id) }.to raise_error(Phase::Gone)
    expect(sent.size).to eq(2) # the flag and its dismissal
  end

  it "sends one refresh for an edit that ends a flag, and none for an edit that ends none or is refused" do
    game.flag_board!(france, 1, nil)
    before = sent.size

    game.edit_position!(1, add("germany", "bur")) # touches Germany, which has no flag
    game.edit_position!(1, { "action" => "date_set", "to_season" => "fall", "to_year" => 1901 }) # touches no power
    expect { game.edit_position!(1, { "action" => "date_set", "to_season" => "fall", "to_year" => 1901 }) }.to raise_error(RulesEngine::EditRefused)
    expect(sent.size).to eq(before)

    game.edit_position!(1, add("france", "gas")) # touches France, which has an open flag
    expect(sent.size).to eq(before + 1)
  end

  it "sends one refresh when a single edit ends two flags" do
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "england" })
    game.flag_board!(france, 1, nil)
    game.flag_board!(england, 1, nil)
    before = sent.size

    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "france" }) # England loses it, France gains it: both flags end

    expect(BoardFlag.where(cleared_at: nil)).to be_empty
    expect(sent.size).to eq(before + 1)
  end

  it "sends nothing for a reveal, a reopening or a draw" do
    game.flag_board!(france, 1, nil)
    before = sent.size

    game.current_phase.reveal!
    game.reopen_latest!(1)
    game.current_phase.reveal!
    game.declare_draw!(1)

    expect(sent.size).to eq(before)
  end

  it "sends after the commit, from outside any transaction the write opened" do
    depth = []
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_wrap_original do |original, *args, **kwargs|
      depth << ActiveRecord::Base.connection.open_transactions
      original.call(*args, **kwargs)
    end
    baseline = ActiveRecord::Base.connection.open_transactions

    flag = game.flag_board!(france, 1, nil)
    game.dismiss_board_flag!(1, flag.id)
    game.flag_board!(england, 1, nil)
    game.edit_position!(1, add("england", "wal"))

    expect(depth.size).to eq(4)
    expect(depth.uniq).to eq([ baseline ])
  end

  it "keeps the write when the cable raises, and logs only the class" do
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(RuntimeError, "secret detail")
    allow(Rails.logger).to receive(:warn)

    flag = game.flag_board!(france, 1, nil)
    game.dismiss_board_flag!(1, flag.id)
    game.flag_board!(england, 1, nil)
    game.edit_position!(1, add("england", "wal"))

    expect(BoardFlag.where(cleared_by: %w[dismissed edit]).count).to eq(2)
    expect(Rails.logger).to have_received(:warn).with("board flag broadcast failed: RuntimeError").exactly(4).times
    expect(Rails.logger).not_to have_received(:warn).with(/secret detail/)
  end
end
