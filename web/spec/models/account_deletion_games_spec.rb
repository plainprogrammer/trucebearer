require "rails_helper"
require_relative "../support/rules_helpers"

# What a deletion does to games (docs/behavior/access.md, "Deleting an account"): none is lost, a running one is handed over
# or retired, and a game left with no host can be claimed by nobody.
RSpec.describe AccountDeletion, "and games" do
  include RulesHelpers

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  # The test adapter keeps every message of the run, and an id comes round again once a transaction is rolled back.
  before { ActionCable.server.pubsub.clear }

  def hosted(power = "england") = Game.start!(host: ann, power: power).game

  def claimed(game, power, account) = game.take_seat!(power).first.tap { |seat| seat.claim_by(account) }.reload

  # A game that ended by a draw after its first phase.
  def finished_game
    hosted.tap do |game|
      game.current_phase.reveal!
      game.declare_draw!(1)
    end
  end

  # A game hosted by someone else in which Ann holds a seat with saved orders, with one phase revealed.
  def game_ann_plays_in
    Game.start!(host: bob, power: "england").game.tap do |game|
      seat = claimed(game, "france", ann)
      seat.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
      game.current_phase.reveal!
      seat.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })
    end
  end

  # Everything a table keeps of its games but a seat's claim and the columns a hand-over or retirement writes.
  def table_record
    { seats: Seat.order(:id).map { |seat| seat.attributes.except("account_id") },
      phases: Phase.order(:id).map(&:attributes),
      orders: SavedOrder.order(:id).map(&:attributes),
      submissions: Submission.order(:id).map(&:attributes),
      step_ins: StepIn.order(:id).map(&:attributes),
      draws: Draw.order(:id).map(&:attributes) }
  end

  def refused(reason, &write) = expect(&write).to(raise_error(AccountDeletion::Refused) { |error| expect(error.reason).to eq(reason) })

  def refreshes(game) = ActionCable.server.pubsub.broadcasts("results:#{game.public_id}").size

  def disconnects = ActionCable.server.pubsub.broadcasts("action_cable/#{ann.id}").map { |message| JSON.parse(message)["type"] }

  describe "the wait before the account's connections are closed" do
    def waits_for(account, **options)
      waits = []
      allow_any_instance_of(AccountDeletion).to receive(:sleep) { |_deletion, seconds| waits << seconds }
      AccountDeletion.run!(account, **options)
      waits
    end

    it "gives the reload messages their head start when a hosted game's phones were told" do
      account = make_account(email: "host@example.org")
      game = Game.start!(host: account, power: "england").game

      expect(waits_for(account, choices: { game.public_id => "retire" })).to eq([ AccountDeletion::SETTLE ])
    end

    it "does not wait when the account hosts no game" do
      expect(waits_for(make_account(email: "guest@example.org"))).to eq([])
    end

    it "does not wait when the caller asks for none" do
      account = make_account(email: "host@example.org")
      game = Game.start!(host: account, power: "england").game

      expect(waits_for(account, choices: { game.public_id => "retire" }, settle: 0)).to eq([])
    end
  end

  it "keeps every seat, order, submission, phase and record of a finished and a running game" do
    game_ann_plays_in
    finished_game
    before = table_record

    described_class.run!(ann)

    expect(table_record).to eq(before)
  end

  it "leaves a finished and a retired game with no host and no link, so neither can be claimed" do
    finished = finished_game
    retired = hosted("france").tap(&:retire!)

    described_class.run!(ann)

    [ finished, retired ].each do |game|
      expect(game.reload).to have_attributes(host_account_id: nil, host_token_digest: nil)
      expect(game).not_to be_claimable
    end
  end

  it "closes joining on a finished game that was still open" do
    game = finished_game
    expect(game.joining_closed_at).to be_nil

    described_class.run!(ann)

    expect(game.reload).not_to be_open
  end

  it "hands a game to the chosen seat, and changes no phase, order, seat or joining state" do
    game = hosted
    france = claimed(game, "france", bob)
    france.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })
    before = table_record

    described_class.run!(ann, choices: { game.public_id => "france" })

    expect(game.reload).to have_attributes(host_account_id: bob.id, host_by_handover: true, joining_closed_at: nil, retired_at: nil)
    expect(Handover.of_game(game.id).pluck(:seat_id)).to eq([ france.id ])
    expect(table_record).to eq(before)
  end

  it "retires as the host's own retirement does, and leaves no host" do
    own = Game.start!(host: bob, power: "england").game.tap(&:retire!).reload
    game = hosted

    described_class.run!(ann, choices: { game.public_id => AccountDeletion::RETIRE })

    game.reload
    expect(game).to be_retired
    expect([ game.joining_closed_at, game.updated_at ]).to all(be_present)
    expect(game.joining_closed_at).to eq(game.retired_at)
    expect(own.joining_closed_at).to eq(own.retired_at) # control: the same shape as a retirement
    expect(game.host_account_id).to be_nil
    expect(game.phases.where(revealed_at: nil).count).to eq(1)
  end

  it "ignores a choice for a game that is over or not this account's" do
    game = finished_game
    other = Game.start!(host: bob, power: "england").game

    described_class.run!(ann, choices: { game.public_id => "france", other.public_id => AccountDeletion::RETIRE })

    expect(other.reload).not_to be_retired
    expect(game.reload).not_to be_retired
  end

  it "refuses a choice that is no candidate, and changes nothing" do
    game = hosted
    game.seats.find_by(power: "england").claim_by(ann)
    game.take_seat!("france") # nobody claimed it

    [ "france", "germany", "atlantis", "england", "", nil ].each do |choice|
      refused(:choices) { described_class.run!(ann, choices: { game.public_id => choice }) }
    end

    expect(game.reload).to have_attributes(host_account_id: ann.id, retired_at: nil)
    expect(Account.where(id: ann.id)).to exist
  end

  it "rolls everything back when a late step raises" do
    game = hosted
    claimed(game, "france", bob)
    other = hosted("germany")
    allow_any_instance_of(Account).to receive(:destroy!).and_raise(ActiveRecord::RecordNotDestroyed)

    expect { described_class.run!(ann, choices: { game.public_id => "france", other.public_id => "retire" }) }
      .to raise_error(ActiveRecord::RecordNotDestroyed)

    expect(game.reload).to have_attributes(host_account_id: ann.id, host_by_handover: false)
    expect(other.reload).to have_attributes(host_account_id: ann.id, retired_at: nil)
    expect(Handover.count).to eq(0)
    expect([ refreshes(game), refreshes(other), disconnects.size ]).to eq([ 0, 0, 0 ])
  end

  it "reloads the phones of every hosted game not already retired, and closes the account's connections" do
    handed = hosted
    claimed(handed, "france", bob)
    finished = finished_game
    retired = hosted("italy").tap(&:retire!)
    before = [ handed, finished, retired ].map { |game| refreshes(game) }

    described_class.run!(ann, choices: { handed.public_id => "france" })

    expect([ handed, finished, retired ].map { |game| refreshes(game) }.zip(before).map { |after, was| after - was }).to eq([ 1, 1, 0 ])
    expect(disconnects).to eq([ "disconnect" ])
  end

  it "keeps the deletion when a broadcast or the disconnect fails" do
    finished_game
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(IOError)
    allow(ActionCable.server).to receive(:remote_connections).and_raise(IOError)

    expect { described_class.run!(ann) }.not_to raise_error

    expect(Account.where(id: ann.id)).to be_empty
  end
end
