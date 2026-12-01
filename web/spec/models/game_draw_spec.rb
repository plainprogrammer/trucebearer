require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 050 D5, D6 (Phase 1): Game#declare_draw!, what it removes, what it records, every refusal and the draw's withdrawn rule.
RSpec.describe Game, "#declare_draw!" do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let!(:england) { game.seats.find_by(power: "england") }
  let!(:france) { game.take_seat!("france").first }
  let(:first_phase) { game.phases.find_by(number: 1) }

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  # England holds LON, France holds PAR; both submit; the phase is revealed. Fall 1901 (phase 2) opens.
  def reveal_first!
    england.save_orders!(first_phase, { "lon" => hold(:england, :lon) }, submit: true)
    france.save_orders!(first_phase, { "par" => hold(:france, :par) }, submit: true)
    first_phase.reveal!
    first_phase.reload
  end

  def second_phase = game.phases.find_by(number: 2)

  # Phase 1 revealed; phase 2 open with orders from two seats and one step-in.
  def with_orders_in_phase_two!
    reveal_first!
    england.save_orders!(second_phase, { "lon" => hold(:england, :lon) }, submit: true)
    france.save_orders!(second_phase, { "par" => hold(:france, :par) })
    StepIn.record!(phase: second_phase, seat: france)
  end

  def refusal_of(&block)
    raised = nil
    begin
      block.call
    rescue Game::DrawRefused => error
      raised = error
    end
    raised&.reason
  end

  it "ends the game: the open phase and its orders, submissions and step-ins are gone, one draws row names it (AC-4.1)" do
    with_orders_in_phase_two!
    phase_two_id = second_phase.id
    phase_two_position = second_phase.position

    draw = game.declare_draw!(1)

    expect(game).to be_over
    expect(game.open_phase).to be_nil
    expect(game.phases.pluck(:number)).to eq([ 1 ])
    expect(SavedOrder.where(phase_id: phase_two_id)).to be_empty
    expect(Submission.where(phase_id: phase_two_id)).to be_empty
    expect(StepIn.count).to eq(0)
    expect(Draw.count).to eq(1)
    expect(draw.phase).to eq(first_phase)
    expect(draw.discarded["phase"]).to eq("number" => 2, "title" => "Fall 1901 · Movement")
    expect(draw.discarded["step_ins"].size).to eq(1)
    expect(draw.discarded["step_ins"].first["power"]).to eq("france")
    expect(draw.position).to eq(phase_two_position)
    expect(draw.reopenings_before).to eq(0)
    expect(draw.discarded.to_json).not_to match(/token|digest|order|"lon"/i)
    expect(game.victory).to be_nil
    expect(game.draw).to eq(draw)
    expect(game.draw_history).to eq([ draw ])
  end

  describe "the first reason a draw cannot be declared, in D5's order (AC-4.4)" do
    it "is :none_revealed in a game with nothing revealed, and :not_latest for a number that is not the latest revealed phase" do
      expect(game.draw_refusal(1)).to eq(:none_revealed)
      expect(game.declarable_phase).to be_nil

      reveal_first!

      expect(game.draw_refusal(1)).to be_nil
      expect(game.draw_refusal(0)).to eq(:not_latest)
      expect(game.draw_refusal(2)).to eq(:not_latest) # the open phase's own number is not a revealed phase
      expect(game.declarable_phase).to eq(first_phase)
    end

    it "is :chain while the open phase is a reopened one, including phase 1 reopened, ahead of :none_revealed" do
      reveal_first!
      game.reopen_latest!(1)

      expect(game.history.count).to eq(0)
      expect(game.draw_refusal(1)).to eq(:chain)
      expect(game.declarable_phase).to be_nil

      first_phase.reload.reveal!
      second_phase.reveal!
      game.reopen_latest!(2)

      expect(game.draw_refusal(1)).to eq(:chain)
      expect(game.draw_refusal(2)).to eq(:chain)
    end

    it "is :over in a game that a draw ended, and in one a win ended, ahead of every other reason" do
      reveal_first!
      game.declare_draw!(1)

      expect(game.draw_refusal(1)).to eq(:over)
      expect(game.draw_refusal(0)).to eq(:over)
      expect(game.declarable_phase).to be_nil

      won = Game.start!(host: host_account, power: "england").game
      centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
      reveal_position!(won, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :england ] })

      expect(won).to be_over
      expect(won.draw_refusal(1)).to eq(:over)
    end

    it "raises DrawRefused with the reason from declare_draw! and writes nothing" do
      with_orders_in_phase_two!

      reason = refusal_of { game.declare_draw!(0) }

      expect(reason).to eq(:not_latest)
      expect(Draw.count).to eq(0)
      expect(game.open_phase).to eq(second_phase)
      expect(SavedOrder.where(phase_id: second_phase.id).count).to eq(2)
      expect(StepIn.count).to eq(1)

      game.declare_draw!(1)

      expect(refusal_of { game.declare_draw!(1) }).to eq(:over)
      expect(Draw.count).to eq(1)
    end
  end

  it "reads its refusals from the database under the lock, not from the query cache (AC-4.4, AC-4.9)" do
    with_orders_in_phase_two!

    ActiveRecord::Base.cache do
      game.draw_refusal(1) # warms the cache for open_phase and history, as DrawsController#find_target does in the same request
      ActiveRecord::Base.uncached(dirties: false) do # the removal another thread would make, without clearing this thread's warmed cache
        removed = game.phases.find_by(number: 2)
        [ StepIn, Reissue, PositionEdit ].each { |model| model.where(phase_id: removed.id).delete_all } # as discard_phase! does, so no foreign key stops the destroy
        removed.discard_orders!
        removed.destroy!
      end

      expect { game.declare_draw!(1) }.to raise_error(Game::DrawRefused) { |error| expect(error.reason).to eq(:over) }
    end

    expect(Draw.count).to eq(0)
  end

  it "makes the second of two draws a refusal under the lock and writes one row (AC-4.4)" do
    with_orders_in_phase_two!
    stale = Game.find(game.id) # the second tap's request: it asked its questions before the first tap's draw landed

    ActiveRecord::Base.cache do
      expect(stale.draw_refusal(1)).to be_nil
      ActiveRecord::Base.uncached(dirties: false) { game.declare_draw!(1) }

      expect { stale.declare_draw!(1) }.to raise_error(Game::DrawRefused) { |error| expect(error.reason).to eq(:over) }
    end

    expect(Draw.count).to eq(1)
    expect(game.phases.pluck(:number)).to eq([ 1 ])
  end

  it "rolls everything back when the record's write raises, and swallows nothing (AC-4.8)" do
    with_orders_in_phase_two!
    allow_any_instance_of(Draw).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)
    expect(Turbo::StreamsChannel).not_to receive(:broadcast_stream_to)

    expect { game.declare_draw! 1 }.to raise_error(ActiveRecord::RecordInvalid)

    expect(game).not_to be_over
    expect(game.open_phase).to eq(second_phase)
    expect(SavedOrder.where(phase_id: second_phase.id).count).to eq(2)
    expect(Submission.where(phase_id: second_phase.id).count).to eq(1)
    expect(StepIn.count).to eq(1)
    expect(Draw.count).to eq(0)
  end

  describe "the broadcast (AC-4.12, model half)" do
    it "sends the content-free results refresh once, after the commit, and nothing for a refused draw" do
      with_orders_in_phase_two!

      expect(Turbo::StreamsChannel).to receive(:broadcast_stream_to).with(:results, game.public_id, content: game.results_refresh_message).once
      game.declare_draw!(1)
      expect { game.declare_draw!(1) }.to raise_error(Game::DrawRefused) # no second message: `.once` above fails if one is sent
    end

    it "stores the draw when the cable raises, and logs one warning naming only the class" do
      with_orders_in_phase_two!
      allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(StandardError, "secret detail")
      allow(Rails.logger).to receive(:warn)

      expect { game.declare_draw!(1) }.not_to raise_error

      expect(Draw.count).to eq(1)
      expect(Rails.logger).to have_received(:warn).with("results broadcast failed: StandardError").once
    end
  end

  describe "a draw's withdrawn rule (AC-5.3)" do
    it "is withdrawn by a reopening of its phase for good, and the latest draw that is not withdrawn stands, at one frozen instant" do
      travel_to(Time.zone.local(2026, 12, 1, 12, 0, 0)) do
        reveal_first!
        first = game.declare_draw!(1)
        expect(game.draw).to eq(first)
        expect(first).not_to be_withdrawn

        game.reopen_latest!(1)
        expect(first.reload).to be_withdrawn
        expect(game.draw).to be_nil

        first_phase.reload.reveal!
        second = game.declare_draw!(1)

        expect(second.reopenings_before).to eq(1)
        expect(first.reload).to be_withdrawn # a withdrawn draw never stands again, whatever the clock says
        expect(second).not_to be_withdrawn
        expect(game.draw).to eq(second)
        expect(game.draw_history.map(&:id)).to eq([ first.id, second.id ])
        expect(first.created_at).to eq(second.created_at) # one instant: only the rank tells them apart from the reopening between them
        expect(first.rank).to be < 2 # the reopening's rank is 2 * its number, 2 for the first (D4)
        expect(second.rank).to be > 2
      end
    end

    it "is told by draw_entries how many reopenings each phase has, from one grouped count, so withdrawn? asks nothing more" do
      reveal_first!
      first = game.declare_draw!(1)
      game.reopen_latest!(1)
      first_phase.reload.reveal!
      second = game.declare_draw!(1)

      entries = game.draw_entries
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        expect(entries.map(&:withdrawn?)).to eq([ true, false ])
      end

      expect(entries.map(&:id)).to eq([ first.id, second.id ])
      expect(queries).to be_empty
    end
  end

  describe "a reveal and a draw, one after the other in either order (AC-4.9)" do
    it "gives a reveal that was past its access check a gone phase when the draw came first, and stores nothing" do
      with_orders_in_phase_two!
      stale = second_phase

      game.declare_draw!(1)

      expect { stale.reveal! }.to raise_error(Phase::Gone)
      expect(game.phases.pluck(:number)).to eq([ 1 ])
      expect(first_phase.reload.adjudication).not_to be_nil
      expect(game.phases.where(revealed_at: nil).count).to eq(0)
      expect(Draw.count).to eq(1)
    end

    it "makes the draw a :not_latest refusal when the reveal came first, removes nothing and leaves one open phase" do
      with_orders_in_phase_two!
      second_phase.reveal!

      expect(refusal_of { game.declare_draw!(1) }).to eq(:not_latest)

      expect(game.phases.pluck(:number)).to eq([ 1, 2, 3 ])
      expect(game.phases.where(revealed_at: nil).count).to eq(1)
      expect(Draw.count).to eq(0)
      expect(game.declarable_phase.number).to eq(2)
    end
  end
end
