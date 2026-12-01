require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 047 Stories 1, 2 and 5 (D1, D2, D3, D5, D10): Game#reopen_latest!, what it removes, what it keeps and what it records.
RSpec.describe Game, "#reopen_latest!" do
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

  it "takes the reveal back: phase 1 is open with its orders, phase 2 and its orders are gone, the results are recorded (AC-1.1)" do
    reveal_first!
    results = first_phase.adjudication
    revealed_at = first_phase.revealed_at
    england.save_orders!(second_phase, { "lon" => hold(:england, :lon) }, submit: true)
    france.save_orders!(second_phase, { "par" => hold(:france, :par) })

    reopened = game.reopen_latest!(1)

    expect(reopened).to eq(first_phase)
    expect(first_phase.reload).to be_open
    expect([ first_phase.adjudication, first_phase.revealed_at ]).to eq([ nil, nil ])
    expect(game.open_phase).to eq(first_phase)
    expect(game.phases.pluck(:number)).to eq([ 1 ])
    expect(SavedOrder.where(phase_id: first_phase.id).count).to eq(2) # phase 1's own orders and submissions are as they were
    expect(Submission.where(phase_id: first_phase.id).count).to eq(2)
    expect(SavedOrder.count).to eq(2)
    expect(Submission.count).to eq(2)
    row = Reopening.sole
    expect([ row.phase, row.results.to_h, row.revealed_at.to_i ]).to eq([ first_phase, results.to_h, revealed_at.to_i ])
  end

  it "reveals again from the saved orders and opens a new phase 2 from the new results (AC-1.5)" do
    reveal_first!
    england.save_orders!(second_phase, { "lon" => hold(:england, :lon) })
    game.reopen_latest!(1)
    england.save_orders!(first_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)

    first_phase.reload.reveal!

    expect(first_phase.reload.adjudication.to_h["outcomes"].map { |o| o["result"] }).to include("succeeded")
    fall = game.open_phase
    expect([ fall.number, fall.title ]).to eq([ 2, "Fall 1901 · Movement" ])
    expect(SavedOrder.where(phase_id: fall.id)).to be_empty
    expect(fall.position.to_h["units"].map { |u| u.dig("location", "province") }).to include("nth")
  end

  describe "refusals (AC-1.2, AC-1.3, AC-1.3a, AC-1.6)" do
    it "refuses the open phase: nothing is revealed" do
      expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable) { |error| expect(error.reason).to eq(:not_revealed) }
      expect(Reopening.count).to eq(0)
    end

    it "refuses a phase that is not the latest revealed one" do
      reveal_first!
      second_phase.reveal!

      expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable) { |error| expect(error.reason).to eq(:not_latest) }
      expect(game.reopen_latest!(2).number).to eq(2)
      expect(game.phases.pluck(:number)).to eq([ 1, 2 ])
    end

    it "refuses an earlier phase while the open phase is itself reopened (the chain)" do
      reveal_first!
      second_phase.reveal!
      game.reopen_latest!(2)

      expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable) { |error| expect(error.reason).to eq(:chain) }
      expect(Reopening.count).to eq(1)

      game.phases.find_by(number: 2).reveal! # revealed again: phase 2 can be reopened, phase 1 cannot
      expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable) { |error| expect(error.reason).to eq(:not_latest) }
    end

    it "makes a second reopening of the same phase a no-op refusal" do
      reveal_first!
      game.reopen_latest!(1)

      expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable)
      expect(Reopening.count).to eq(1)
    end

    it "knows which phase the host's page may offer" do
      expect(game.reopenable_phase).to be_nil
      reveal_first!
      expect(game.reopenable_phase).to eq(first_phase)
      game.reopen_latest!(1)
      expect(game.reopenable_phase).to be_nil
    end
  end

  describe "what is removed with the next phase (AC-2.4, AC-2.5)" do
    before do
      reveal_first!
      england.save_orders!(second_phase, { "lon" => hold(:england, :lon) }, submit: true)
      StepIn.record!(phase: second_phase, seat: france)
      @old_token = game.reissue_seat!(france)
      game.edit_position!(2, { "action" => "date_set", "to_season" => "fall", "to_year" => 1902 })
    end

    it "snapshots the step-ins, the reissues and the board changes, with no order, no count and no token, and removes the rows" do
      preview = game.reopen_preview
      expect([ preview.orders, preview.step_ins, preview.reissued, preview.board_changes, preview.title ]).to eq([ 1, 1, 1, 1, "Fall 1902 · Movement" ])

      game.reopen_latest!(1)

      snapshot = Reopening.sole.discarded
      expect(snapshot["phase"]).to eq("number" => 2, "title" => "Fall 1902 · Movement")
      expect(snapshot["step_ins"].map { |s| s["power"] }).to eq([ "france" ])
      expect(snapshot["seat_reissues"].map { |s| s["power"] }).to eq([ "france" ])
      expect(snapshot["board_changes"].first["detail"]).to include("action" => "date_set")
      expect(snapshot.to_json).not_to match(/token|digest|order|"lon"/i)
      expect(snapshot.values_at("step_ins", "seat_reissues", "board_changes").flatten.map { |item| item["at"] }).to all(match(/\A\d{4}-\d\d-\d\dT/))
      expect([ StepIn.count, Reissue.count, PositionEdit.count ]).to eq([ 0, 0, 0 ])
      expect(game.host_history.map(&:kind)).to eq([ :reopening ]) # only the reopening is left
    end

    it "does not undo a reissue: the new token still opens the seat (AC-2.5)" do
      game.reopen_latest!(1)

      expect(game.seat_for(@old_token)).to eq(france)
    end
  end

  it "counts the saved orders in the next phase for the warning, over all seats (D4)" do
    reveal_first!
    england.save_orders!(second_phase, { "lon" => hold(:england, :lon) })
    france.save_orders!(second_phase, { "par" => hold(:france, :par) })

    expect(game.reopen_preview.orders).to eq(2)
  end

  it "records the position the replaced results came from, which a later board edit does not change (AC-2.5a)" do
    reveal_first!
    edited = first_phase.position
    game.reopen_latest!(1)
    game.edit_position!(1, { "action" => "date_set", "to_season" => "spring", "to_year" => 1902 })

    row = Reopening.sole
    expect(row.position).to eq(edited)
    expect(first_phase.reload.position).not_to eq(edited)
  end

  describe "the record (AC-5.1, AC-5.2)" do
    it "can't be changed or removed, and holds no column for an order or a count" do
      reveal_first!
      game.reopen_latest!(1)
      row = Reopening.sole

      expect { row.update!(revealed_at: Time.current) }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { row.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect(Reopening.column_names).to match_array(%w[id phase_id results position revealed_at discarded created_at])
    end

    it "keeps one row for each reopening: the second holds the results of the second reveal" do
      reveal_first!
      game.reopen_latest!(1)
      england.save_orders!(first_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
      first_phase.reload.reveal!
      second_results = first_phase.reload.adjudication

      game.reopen_latest!(1)

      rows = first_phase.reopenings.to_a
      expect(rows.size).to eq(2)
      expect(rows.last.results.to_h).to eq(second_results.to_h)
      expect(rows.first.results.to_h).not_to eq(second_results.to_h)
    end

    it "rejects a snapshot of the wrong shape" do
      reveal_first!
      row = Reopening.new(phase: first_phase, results: first_phase.adjudication, position: first_phase.position, revealed_at: Time.current, discarded: { "x" => 1 })

      expect(row).not_to be_valid
    end
  end

  it "stores nothing when the write of the record fails (AC-1.8)" do
    reveal_first!
    england.save_orders!(second_phase, { "lon" => hold(:england, :lon) })
    allow_any_instance_of(Reopening).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)

    expect { game.reopen_latest!(1) }.to raise_error(ActiveRecord::RecordInvalid)

    expect(first_phase.reload).not_to be_open
    expect(game.open_phase).to eq(second_phase)
    expect(SavedOrder.where(phase_id: second_phase.id).count).to eq(1)
    expect(Reopening.count).to eq(0)
  end

  describe "a stale writer meets a removed phase (D10, AC-1.9, AC-3.8)" do
    it "refuses a reveal of the removed phase, a save for it and a step-in into it, and stores nothing" do
      reveal_first!
      stale = second_phase
      game.reopen_latest!(1)

      expect { stale.reveal! }.to raise_error(Phase::Gone)
      expect { england.save_orders!(stale, { "lon" => hold(:england, :lon) }) }.to raise_error(Phase::Gone)
      expect { StepIn.record!(phase: stale, seat: france) }.to raise_error(Phase::Gone)
      expect(game.edit_position!(1, { "action" => "date_set", "to_season" => "spring", "to_year" => 1902 })).to be_a(PositionEdit)
      expect { game.edit_position!(2, { "action" => "date_set", "to_season" => "fall", "to_year" => 1903 }) }.to raise_error(Phase::Gone)
      expect(game.phases.count).to eq(1)
    end

    it "keeps the reveal of the phase after a reopening exclusive: either order leaves one open phase" do
      reveal_first!
      second = second_phase
      second.reveal!
      expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable)
      expect(game.phases.where(revealed_at: nil).count).to eq(1)
    end

    # The questions ReopeningsController#find_target asks before it calls reopen_latest!, in the same request, so the query cache holds their answers.
    def warm_the_cache_as_the_controller_does(number)
      game.phases.find_by(number: number)
      game.current_phase
      game.open_phase&.reopened?
      game.history.last
    end

    # The other writer's commit, made on another connection in life: it does not clear this thread's warmed cache. (Phase#reveal! itself cannot stand in
    # for it here: it clears the cache of the thread that runs it, so the reveal that lands first is written as rows, as a second connection would.)
    def commit_elsewhere(&block) = ActiveRecord::Base.uncached(dirties: false, &block)

    def reveal_second_elsewhere
      commit_elsewhere do
        second = second_phase
        result = RulesEngine.adjudicate(second.position, [])
        Phase.where(id: second.id).update_all(adjudication: result, revealed_at: Time.current)
        game.phases.create!(number: 3, position: RulesEngine.next_phase(result.position).position)
      end
    end

    it "reads the latest revealed phase from the database under the lock, not from the query cache (D10, #168)" do
      reveal_first!

      ActiveRecord::Base.cache do
        warm_the_cache_as_the_controller_does(1)
        reveal_second_elsewhere # a quick second tap on Reveal lands first: phase 1 is no longer the latest revealed phase

        expect { game.reopen_latest!(1) }.to raise_error(Game::NotReopenable) { |error| expect(error.reason).to eq(:not_latest) }
      end

      expect(Reopening.count).to eq(0)
      expect(game.phases.pluck(:number)).to eq([ 1, 2, 3 ]) # nothing was discarded: phase 3 is still the open phase
      expect(game.open_phase.number).to eq(3)
      expect(first_phase.reload.revealed_at).not_to be_nil
    end

    # A guard, not the red test of #168: it is green without the fix too (then as a :chain refusal, because that check reads the reopened phase's own
    # reopenings, which the controller never asked about, so the cache holds no answer for it). With the fix every check is fresh: the phase is open.
    it "makes the second of two reopenings of the same phase a refusal and writes one record (D10)" do
      reveal_first!
      stale = Game.find(game.id) # the second tap's request: it asked its questions before the first tap's reopening landed

      ActiveRecord::Base.cache do
        warm_the_cache_as_the_controller_does(1)
        stale.phases.find_by(number: 1)
        stale.history.last
        commit_elsewhere { game.reopen_latest!(1) }

        expect { stale.reopen_latest!(1) }.to raise_error(Game::NotReopenable) { |error| expect(error.reason).to eq(:not_revealed) }
      end

      expect(Reopening.count).to eq(1)
    end
  end

  describe "a step-in made before the reopening (D8, AC-4.2a)" do
    it "is over with the reopening, and one made after it is active" do
      england.save_orders!(first_phase, { "lon" => hold(:england, :lon) })
      before = StepIn.record!(phase: first_phase, seat: france)
      first_phase.reveal!
      game.reopen_latest!(1)
      after = StepIn.record!(phase: first_phase.reload, seat: france)

      expect(before.reload).not_to be_active
      expect(after).to be_active
    end
  end

  describe "the history (D12, AC-5.4)" do
    it "lists the reopening after the reveal it undoes, and the first phase has no reveal row while it is open" do
      reveal_first!
      game.reopen_latest!(1)

      expect(game.host_history.map(&:kind)).to eq([ :reopening ])
      expect(game.host_history.first.phase).to eq(first_phase)
    end

    it "sorts the reopening after the reveal row of its phase at one instant" do
      travel_to(Time.zone.local(2026, 12, 1, 12, 0, 0)) do
        reveal_first!
        game.reopen_latest!(1)
        first_phase.reload.reveal!
      end

      expect(game.host_history.map(&:kind)).to eq(%i[reveal reopening]) # the reveal row is the phase's latest reveal; the kind order puts the reopening after it
    end
  end

  it "never sorts a later phase's reopening before an earlier phase's rows at one instant (AC-5.4)" do
    travel_to(Time.zone.local(2026, 12, 1, 12, 0, 0)) do
      reveal_first!
      second_phase.reveal!
      game.reopen_latest!(2)
    end

    expect(game.host_history.map { |entry| [ entry.kind, entry.phase.number ] }).to eq([ [ :reveal, 1 ], [ :reopening, 2 ] ])
  end

  describe "a phase that ended the game (D9, AC-7.2)" do
    let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

    before do
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :england ] })
    end

    it "is over, can be reopened, removes nothing and is no longer over" do
      expect(game).to be_over
      expect(game.reopen_preview).to be_nil

      game.reopen_latest!(1)

      expect(game).not_to be_over
      expect(game.open_phase.number).to eq(1)
      expect(Reopening.sole.discarded).to eq("phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [], "drift_flags" => [])
    end
  end

  it "tells the status stream and the results stream after the commit, and a failed cable call does not fail it (AC-3.5)" do
    reveal_first!
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(StandardError)

    expect { game.reopen_latest!(1) }.not_to raise_error
    expect(game.open_phase).to eq(first_phase)
  end
end
