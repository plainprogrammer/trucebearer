require "rails_helper"
require_relative "../support/rules_helpers"

RSpec::Matchers.define_negated_matcher :not_change, :change

# A retired game takes no write, whatever the writer read before the retirement (docs/behavior/phase-lifecycle.md, "Retiring a game").
RSpec.describe "Writing to a retired game" do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let!(:france_and_token) { game.take_seat!("france") }

  # Phase 1 revealed with England's and France's holds; phase 2 is open with a saved order, a submission and France's open flag.
  before do
    england = game.seats.find_by(power: "england")
    france = france_and_token.first
    england.save_orders!(game.open_phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    france.save_orders!(game.open_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })
    game.open_phase.reveal!
    england.save_orders!(game.open_phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    game.flag_board!(france, 2, "Belgium")
  end

  # Objects a request loaded before the host retired the game.
  let!(:stale) do
    loaded = Game.find(game.id)
    { game: loaded, phase: loaded.open_phase, england: loaded.seats.find_by(power: "england"), france: loaded.seats.find_by(power: "france") }
  end

  def everything
    [ Game, Phase, Seat, SavedOrder, Submission, StepIn, Reissue, PositionEdit, BoardFlag, Reopening, Draw ].map { |model| model.order(:id).map(&:attributes) }
  end

  def broadcasts = %w[results seat_status host_flags].map { |kind| ActionCable.server.pubsub.broadcasts("#{kind}:#{game.public_id}").size }

  WRITERS = {
    "a save" => ->(s) { s[:england].save_orders!(s[:phase], { "lon" => "" }, submit: true) },
    "a reveal" => ->(s) { s[:phase].reveal! },
    "a reissue" => ->(s) { s[:game].reissue_seat!(s[:france]) },
    "a step-in" => ->(s) { s[:game].step_in!(s[:phase], "france", unheld: false) },
    "a step-in into a power nobody holds" => ->(s) { s[:game].step_in!(s[:phase], "italy", unheld: true) },
    "a board edit" => ->(s) { s[:game].edit_position!(2, { "action" => "owner_set", "center" => "bel", "to" => "germany" }) },
    "a flag" => ->(s) { s[:game].flag_board!(s[:england], 2, "Holland") },
    "a dismissal" => ->(s) { s[:game].dismiss_board_flag!(2, BoardFlag.sole.id) },
    "a reopening" => ->(s) { s[:game].reopen_latest!(1) },
    "a draw" => ->(s) { s[:game].declare_draw!(1) }
  }.freeze

  WRITERS.each do |name, write|
    it "#{name} by a stale object is refused, changes nothing and sends nothing" do
      game.retire!
      before = everything
      sent = broadcasts

      expect { write.call(stale) }.to raise_error(Game::Retired)

      expect(everything).to eq(before)
      expect(broadcasts).to eq(sent)
    end
  end

  it "a reveal of an already revealed phase is refused too" do
    revealed = game.phases.find_by(number: 1)
    game.retire!

    expect { revealed.reveal! }.to raise_error(Game::Retired)
  end

  it "a join by a stale object finds joining closed and makes no seat" do
    game.retire!

    expect { stale[:game].take_seat!("italy") }.to raise_error(Game::NotOpen).and not_change(Seat, :count)
  end

  it "a status broadcast after the retirement sends nothing, from any writer's stale object" do
    game.retire!
    sent = broadcasts

    stale[:game].broadcast_seat_status
    stale[:phase].game.broadcast_seat_status

    expect(broadcasts).to eq(sent)
  end
end

# Two requests at once, on two real database connections: the lock decides which of a retirement and a reveal or a draw comes first.
# The first is held inside its own transaction and the second is let start while it is held.
RSpec.describe Game, "#retire! against a reveal and a draw of the same open phase" do
  include RulesHelpers

  self.use_transactional_tests = false

  after { [ Draw, BoardFlag, Submission, SavedOrder, Phase, Seat, Game, Account ].each(&:delete_all) }

  let(:game) { Game.start!(host: host_account, power: "england").game }

  def in_thread
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { yield }
    rescue StandardError => error
      error
    end
  end

  def in_waiting_thread(waited)
    in_thread do
      Game.connection.raw_connection.busy_handler do |count|
        waited << true if count.zero?
        sleep 0.001
        true
      end
      begin
        yield
      ensure
        current = Game.connection.raw_connection
        current.busy_handler_timeout = 5000 unless current.closed?
      end
    end
  end

  # Holds the first call of `receiver.method` until released, inside whatever transaction made it, runs `second` meanwhile and returns both values.
  def race(receiver, method, first:, second:)
    entered = Queue.new
    release = Queue.new
    waited = Queue.new
    allow(receiver).to receive(method).and_wrap_original do |original, *args, **kwargs, &block|
      entered << true
      release.pop(timeout: 10)
      original.call(*args, **kwargs, &block)
    end

    one = in_thread(&first)
    expect(entered.pop(timeout: 10)).to be(true)
    two = in_waiting_thread(waited, &second)
    expect(waited.pop(timeout: 10)).to be(true) # the second request is blocked by the first's lock
    release << true
    [ one.value, two.value ]
  end

  def retire = -> { Game.find(game.id).retire! }

  # Phase 1 revealed, phase 2 open: what a draw after phase 1 needs.
  def with_a_revealed_phase = game.open_phase.reveal!

  it "retirement first: the reveal of the same phase writes nothing" do
    phase = game.open_phase

    one, two = race(Game, :listed, first: retire, second: -> { Phase.find(phase.id).reveal! })

    expect(one).to be(true)
    expect(two).to be_a(Game::Retired)
    expect(phase.reload).to be_open
    expect(Phase.where(game_id: game.id).count).to eq(1)
  end

  it "reveal first: it completes, and the retirement then retires the game it left" do
    phase = game.open_phase

    one, two = race(RulesEngine, :adjudicate, first: -> { Phase.find(phase.id).reveal! }, second: retire)

    expect(one).to have_attributes(status: :revealed)
    expect(two).to be(true)
    expect(phase.reload).not_to be_open
    expect(Game.find(game.id)).to be_retired.and be_over
  end

  it "retirement first: the draw writes nothing and the open phase stays" do
    with_a_revealed_phase

    one, two = race(Game, :listed, first: retire, second: -> { Game.find(game.id).declare_draw!(1) })

    expect(one).to be(true)
    expect(two).to be_a(Game::Retired)
    expect(Draw.count).to eq(0)
    expect(Phase.where(game_id: game.id).count).to eq(2)
  end

  it "draw first: it completes, and the retirement then retires the drawn game" do
    with_a_revealed_phase

    one, two = race(Draw, :create!, first: -> { Game.find(game.id).declare_draw!(1) }, second: retire)

    expect(one).to be_a(Draw)
    expect(two).to be(true)
    expect(Game.find(game.id)).to be_retired.and be_finished
  end
end
