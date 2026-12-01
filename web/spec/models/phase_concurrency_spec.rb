require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 022 D8, AC-4.9, AC-6.4: two requests at once, on two real database connections.
#
# The examples switch the fixture transaction off (with it on, both threads would share one connection and never wait),
# so they clean up after themselves. The interleaving is forced, not hoped for: the reveal is held inside
# RulesEngine.adjudicate, the second request starts while it is held, and only then is the first let go.
RSpec.describe Phase, "under concurrent requests" do
  include RulesHelpers

  self.use_transactional_tests = false

  after { [ Reopening, StepIn, Reissue, PositionEdit, Submission, SavedOrder, Phase, Seat, Game, Account ].each(&:delete_all) }

  # Runs the block on its own thread and its own connection. The thread's value is the block's value, or the error it raised.
  def in_thread
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { yield }
    rescue StandardError => error
      error
    end
  end

  # Holds each call of RulesEngine.adjudicate until `gate` gets a value, and reports on `entered` when one is reached. In these
  # examples only the first reveal gets that far: the second must be refused by the lock before it adjudicates.
  def hold_adjudication(entered:, gate:, calls:)
    allow(RulesEngine).to receive(:adjudicate).and_wrap_original do |original, *args|
      calls << 1
      entered << true
      gate.pop(timeout: 10)
      original.call(*args)
    end
  end

  # Like in_thread, and reports on `waited` the first time this thread's connection has to wait for the database lock. That is
  # what proves the second request was blocked by the first, rather than only slow to start.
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
        current.busy_handler_timeout = 5000 unless current.closed? # back to the handler Rails installs
      end
    end
  end

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:england) { game.seats.find_by(power: "england") }
  let(:phase_id) { game.current_phase.id }

  it "starts every write transaction by taking the database's write lock (D8)" do
    held = Queue.new
    release = Queue.new
    holder = in_thread do
      Game.transaction do
        Game.connection.select_value("SELECT 1") # Rails opens a transaction lazily, so the first statement is what takes the lock
        held << true
        release.pop(timeout: 10)
      end
    end
    held.pop(timeout: 10)

    outcome = in_thread do
      Game.connection.raw_connection.busy_handler_timeout = 200 # not busy_timeout=, which would hold Ruby's global lock while it waits
      begin
        Game.transaction { Game.connection.select_value("SELECT 1") }
      rescue StandardError => error
        error
      ensure
        # Rails may have replaced the connection after the failure, so the current one is put back, not the one captured earlier.
        current = Game.connection.raw_connection
        current.busy_handler_timeout = 5000 unless current.closed?
      end
    end.value

    expect(outcome).to be_a(StandardError)
    expect(outcome.message).to match(/locked|busy/i)
  ensure
    release << true
    holder.join
  end

  # Spec 022 AC-4.9 for each phase type (spec 046 AC-1.8): one reveal wins, the other finds the phase revealed, one next phase exists.
  {
    "a movement phase" => nil,
    "a retreat phase" => -> { rules_position(units: [ %i[germany army vie] ], phase: "retreat", dislodged: [ %i[austria army vie boh] ]) },
    "an adjustment phase" => -> { rules_position(units: [ %i[germany army pru] ], ownership: { kie: :germany, mun: :germany, war: :germany }, season: "fall", phase: "adjustment") }
  }.each do |kind, position|
    it "adjudicates once when two reveals of #{kind} arrive together (AC-4.9, spec 046 AC-1.8)" do
      Phase.find(phase_id).update_columns(position: instance_exec(&position)) if position
      entered = Queue.new
      gate = Queue.new
      waited = Queue.new
      calls = []
      hold_adjudication(entered: entered, gate: gate, calls: calls)
      id = phase_id
      first = second = nil

      first = in_thread { Phase.find(id).reveal! }
      expect(entered.pop(timeout: 10)).to be(true) # the first reveal is inside the adjudication, holding the lock
      second = in_waiting_thread(waited) { Phase.find(id).reveal! }
      expect(waited.pop(timeout: 10)).to be(true) # the second had to wait for the lock
      expect(second).to be_alive

      gate << true
      results = [ first.value, second.value ]

      expect(results).to eq([ Phase::Reveal.new(status: :revealed), Phase::Reveal.new(status: :already) ])
      expect(calls.size).to eq(1)
      expect(Phase.where(game_id: game.id).order(:number).pluck(:number, :revealed_at).map { |number, at| [ number, at.nil? ] })
        .to eq([ [ 1, false ], [ 2, true ] ])
    ensure
      gate << true
      [ first, second ].compact.each { |thread| thread.join(10) } # nothing may still be writing when the clean-up runs
    end
  end

  # Spec 047 D10, AC-1.9: a reopening and a reveal of the phase after it, at the same time, on two real connections.
  describe "a reopening and a reveal arriving together" do
    let!(:first_id) { game.current_phase.id }

    before { Phase.find(first_id).reveal! } # phase 2 is open, phase 1 revealed

    it "lets the reveal win and refuses the reopening: phase 1 is no longer the latest revealed phase" do
      second_id = game.open_phase.id
      entered = Queue.new
      gate = Queue.new
      waited = Queue.new
      hold_adjudication(entered: entered, gate: gate, calls: [])
      reveal = reopen = nil

      reveal = in_thread { Phase.find(second_id).reveal! }
      expect(entered.pop(timeout: 10)).to be(true)
      reopen = in_waiting_thread(waited) { Game.find(game.id).reopen_latest!(1) }
      expect(waited.pop(timeout: 10)).to be(true) # the reopening had to wait for the reveal
      gate << true

      expect(reveal.value).to eq(Phase::Reveal.new(status: :revealed))
      expect(reopen.value).to be_a(Game::NotReopenable)
      expect(reopen.value.reason).to eq(:not_latest)
      expect(Reopening.count).to eq(0)
      expect(Phase.where(game_id: game.id, revealed_at: nil).count).to eq(1)
    ensure
      gate << true
      [ reveal, reopen ].compact.each { |thread| thread.join(10) }
    end

    it "lets the reopening win and gives the waiting reveal Phase::Gone, with nothing stored for it" do
      second = game.open_phase
      entered = Queue.new
      gate = Queue.new
      waited = Queue.new
      allow_any_instance_of(Phase).to receive(:discard_orders!).and_wrap_original do |original, *args|
        entered << true
        gate.pop(timeout: 10)
        original.call(*args)
      end
      reopen = reveal = nil

      reopen = in_thread { Game.find(game.id).reopen_latest!(1) }
      expect(entered.pop(timeout: 10)).to be(true)
      reveal = in_waiting_thread(waited) { second.reveal! }
      expect(waited.pop(timeout: 10)).to be(true)
      gate << true

      expect(reopen.value).to eq(Phase.find(first_id))
      expect(reveal.value).to be_a(Phase::Gone)
      expect(Phase.where(game_id: game.id).pluck(:number)).to eq([ 1 ])
      expect(Phase.find(first_id)).to be_open
    ensure
      gate << true
      [ reveal, reopen ].compact.each { |thread| thread.join(10) }
    end
  end

  it "refuses a save that was waiting for the lock when the reveal committed, and stores nothing (AC-6.4)" do
    entered = Queue.new
    gate = Queue.new
    waited = Queue.new
    calls = []
    hold_adjudication(entered: entered, gate: gate, calls: calls)
    id = phase_id
    seat = england
    reveal = save = nil

    reveal = in_thread { Phase.find(id).reveal! }
    expect(entered.pop(timeout: 10)).to be(true)
    save = in_waiting_thread(waited) { seat.save_orders!(Phase.find(id), { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true) }
    expect(waited.pop(timeout: 10)).to be(true) # the save had to wait for the reveal

    gate << true

    expect(reveal.value).to eq(Phase::Reveal.new(status: :revealed))
    expect(save.value).to be_a(Phase::Revealed)
    expect(SavedOrder.count).to eq(0)
    expect(Submission.count).to eq(0)
  ensure
    gate << true
    [ reveal, save ].compact.each { |thread| thread.join(10) }
  end

  it "includes a save that finished before the reveal: the stored orders equal the orders adjudicated (AC-6.4)" do
    order = move(:england, :lon, :nth)
    saved = in_thread { england.save_orders!(Phase.find(phase_id), { "lon" => json_of(order) }) }.value
    expect(saved).to eq(Seat::Saved.new(changed: true, submitted: false))

    in_thread { Phase.find(phase_id).reveal! }.value

    adjudicated = Phase.find(phase_id).adjudication.outcomes.select(&:submitted).map(&:order)
    expect(adjudicated).to eq(SavedOrder.all.map(&:content))
    expect(adjudicated).to eq([ order ])
  end
end
