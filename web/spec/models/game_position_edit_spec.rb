require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Game#edit_position!, what it clears, what it records and what it tells the status stream.
RSpec.describe Game, "#edit_position!" do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }
  let(:phase) { game.current_phase }
  let!(:england) { game.seats.find_by(power: "england") }
  let!(:france) { game.take_seat!("france").first }
  let!(:germany) { game.take_seat!("germany").first }

  ADD = { "action" => "unit_added", "power" => "france", "type" => "army", "province" => "bur", "coast" => nil }.freeze
  MOVE = { "action" => "unit_moved", "from" => "par", "to" => "bur", "to_coast" => nil }.freeze
  REMOVE = { "action" => "unit_removed", "province" => "par" }.freeze
  OWNER = { "action" => "owner_set", "center" => "bel", "to" => "germany" }.freeze
  DATE = { "action" => "date_set", "to_season" => "fall", "to_year" => 1901 }.freeze

  # England and France have orders, Germany too; England and France have submitted.
  def order_everyone
    england.save_orders!(phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    france.save_orders!(phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    germany.save_orders!(phase, { "ber" => json_of(rules_order(:hold, :germany, :ber)) })
  end

  def counts = [ SavedOrder.where(phase_id: phase.id).count, Submission.where(phase_id: phase.id).count ]

  describe "an edit that moves units" do
    { "adds" => ADD, "moves" => MOVE, "removes" => REMOVE }.each do |name, intent|
      it "#{name} a unit and clears every seat's orders and submissions" do
        order_everyone
        expect(counts).to eq([ 3, 2 ])

        row = game.edit_position!(1, intent)

        expect(row).to be_a(PositionEdit).and be_persisted
        expect(counts).to eq([ 0, 0 ])
        expect(phase.reload.position).not_to eq(RulesEngine.starting_position)
      end
    end

    it "leaves a revealed phase's orders alone" do
      order_everyone
      phase.reveal!
      next_phase = game.current_phase
      france.save_orders!(next_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })

      game.edit_position!(2, ADD)

      expect(SavedOrder.where(phase_id: phase.id).count).to eq(3)
      expect(SavedOrder.where(phase_id: next_phase.id).count).to eq(0)
    end
  end

  describe "an edit that keeps orders" do
    { "an owner edit" => OWNER, "a date edit" => DATE }.each do |name, intent|
      it "keeps every order and submission after #{name}" do
        order_everyone

        game.edit_position!(1, intent)

        expect(counts).to eq([ 3, 2 ])
      end
    end
  end

  describe "what a movement-phase edit tells the status list when nobody has submitted" do
    before { allow(game).to receive(:broadcast_seat_status) }

    it "tells it when an edit takes a power's last unit, and when one gives a power its first" do
      lone = rules_position(units: [ %i[england army lon], %i[france army par] ])
      phase.update_columns(position: lone)

      game.edit_position!(1, REMOVE)
      game.edit_position!(1, ADD)

      expect(game).to have_received(:broadcast_seat_status).twice
    end

    it "says nothing when every power keeps or keeps lacking a unit" do
      game.edit_position!(1, MOVE)

      expect(game).not_to have_received(:broadcast_seat_status)
    end
  end

  describe "a refused edit" do
    it "clears nothing and writes no record, whether the engine or the no-change rule refused it" do
      order_everyone

      expect { game.edit_position!(1, ADD.merge("type" => "fleet")) }.to raise_error(RulesEngine::EditRefused) { |e| expect(e.reason).to eq(:fleet_inland) }
      expect { game.edit_position!(1, OWNER.merge("center" => "lon", "to" => "england")) }
        .to raise_error(RulesEngine::EditRefused) { |e| expect(e.reason).to eq(:no_change) }
      expect { game.edit_position!(1, DATE.merge("to_season" => "spring")) }.to raise_error(RulesEngine::EditRefused) { |e| expect(e.reason).to eq(:no_change) }

      expect(counts).to eq([ 3, 2 ])
      expect(PositionEdit.count).to eq(0)
    end

    it "refuses a move to where the unit already is" do
      expect { game.edit_position!(1, { "action" => "unit_moved", "from" => "par", "to" => "par", "to_coast" => nil }) }
        .to raise_error(RulesEngine::EditRefused) { |e| expect(e.reason).to eq(:no_change) }
      expect(PositionEdit.count).to eq(0)
    end
  end

  describe "the record" do
    it "writes exactly one row for each successful edit, with the phase and the detail" do
      [ ADD, OWNER, DATE ].each { |intent| game.edit_position!(1, intent) }

      expect(PositionEdit.order(:id).map { |row| row.detail["action"] }).to eq(%w[unit_added owner_set date_set])
      expect(PositionEdit.pluck(:phase_id).uniq).to eq([ phase.id ])
    end

    it "rolls the whole edit back when the record can't be written" do
      order_everyone
      allow(PositionEdit).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)

      expect { game.edit_position!(1, ADD) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(phase.reload.position).to eq(RulesEngine.starting_position)
      expect(counts).to eq([ 3, 2 ])
    end
  end

  describe "the status stream" do
    before { allow(game).to receive(:broadcast_seat_status) }

    it "is told once when a submission was withdrawn" do
      order_everyone
      allow(game).to receive(:broadcast_seat_status)

      game.edit_position!(1, ADD)

      expect(game).to have_received(:broadcast_seat_status).once
    end

    it "is not told when nothing was withdrawn, or when the edit keeps orders" do
      game.edit_position!(1, ADD.merge("province" => "tyr"))
      order_everyone
      game.edit_position!(1, OWNER)

      expect(game).not_to have_received(:broadcast_seat_status)
    end

    it "stands when the cable raises" do
      order_everyone
      RSpec::Mocks.space.proxy_for(game).reset
      allow(Turbo::StreamsChannel).to receive(:broadcast_update_to).and_raise(StandardError)

      expect { game.edit_position!(1, ADD) }.not_to raise_error
      expect(PositionEdit.count).to eq(1)
    end
  end

  # England owns LON, EDI, LVP and NWY and has an army in YOR and a fleet in NTH, so it is owed 2 builds.
  describe "in an adjustment phase" do
    let(:owned) { { lon: :england, edi: :england, lvp: :england, nwy: :england } }
    let(:build) { ->(at) { json_of(rules_order(:build, :england, at, unit_type: "army", coast: nil)) } }
    let(:to_germany) { { "action" => "owner_set", "center" => "nwy", "to" => "germany" } }
    let(:next_year) { { "action" => "date_set", "to_season" => "fall", "to_year" => 1902 } }

    before do
      phase.update_columns(position: rules_position(units: [ [ :england, :army, :yor ], [ :england, :fleet, :nth ] ], ownership: owned,
                                                     phase: "adjustment", season: "fall"))
      england.save_orders!(phase, { "lon" => build.call("lon"), "edi" => build.call("edi") }, submit: true)
      allow(game).to receive(:broadcast_seat_status)
    end

    it "clears every seat's orders and submissions after an owner edit that leaves one build due" do
      expect(counts).to eq([ 2, 1 ])

      row = game.edit_position!(1, to_germany)

      expect(row.clears_orders?(:adjustment)).to be(true)
      expect(counts).to eq([ 0, 0 ])
      expect(Duties.for(phase.reload.position, "england").builds_due).to eq(1)
      expect(game).to have_received(:broadcast_seat_status).once
    end

    it "keeps orders after a date edit, and tells the status list all the same" do
      game.edit_position!(1, next_year)

      expect(counts).to eq([ 2, 1 ])
      expect(game).to have_received(:broadcast_seat_status).once
    end

    it "removes a home center from the builds a seat can place after a unit edit fills it, and clears orders" do
      expect(Duties.for(phase.position, "england").build_provinces).to eq(%w[edi lon lvp])

      game.edit_position!(1, { "action" => "unit_added", "power" => "france", "type" => "army", "province" => "lon", "coast" => nil })

      expect(Duties.for(phase.reload.position, "england").build_provinces).to eq(%w[edi lvp])
      expect(counts).to eq([ 0, 0 ])
      expect(game).to have_received(:broadcast_seat_status).once
    end

    it "tells the status list when nobody had submitted, because a seat can change between Nothing to do and Not submitted" do
      england.clear_orders!(phase)
      game.edit_position!(1, next_year)

      expect(game).to have_received(:broadcast_seat_status).once
    end

    it "lets board_cleared_at see an owner edit here" do
      expect(game.board_cleared_at(phase)).to be_nil
      game.edit_position!(1, to_germany)

      expect(game.board_cleared_at(phase)).to be_present
    end
  end

  describe "in a retreat phase" do
    before do
      phase.update_columns(position: rules_position(units: [ [ :germany, :army, :yor ] ], phase: "retreat", dislodged: [ [ :england, :army, :lon, :yor ] ]))
      allow(game).to receive(:broadcast_seat_status)
    end

    it "tells the status list after any edit, even when no submission was withdrawn, and keeps an owner edit's orders" do
      game.edit_position!(1, OWNER)
      game.edit_position!(1, DATE)

      expect(game).to have_received(:broadcast_seat_status).twice
    end
  end

  describe "a phase that was revealed" do
    it "raises Phase::Revealed for the number of a revealed phase and writes nothing" do
      phase.reveal!
      before = game.current_phase.position

      expect { game.edit_position!(1, ADD) }.to raise_error(Phase::Revealed)

      expect(game.current_phase.reload.position).to eq(before)
      expect(PositionEdit.count).to eq(0)
    end
  end

  describe "the history" do
    it "lists reissues, step-ins and edits together, oldest first, with a reissue before a step-in before an edit at one instant" do
      now = Time.current.change(usec: 0)
      travel_to(now) do
        row = game.edit_position!(1, ADD)
        StepIn.record!(phase: phase, seat: france)
        game.reissue_seat!(france)
        expect(game.seat_history.map(&:kind)).to eq(%i[reissue step_in position_edit])
        expect(game.seat_history.last).to eq(row)
      end
      travel_to(now + 1.minute) { game.edit_position!(1, OWNER) }
      expect(game.seat_history.map(&:kind)).to eq(%i[reissue step_in position_edit position_edit])
    end

    it "keeps an edit made in a phase that was revealed since" do
      game.edit_position!(1, ADD)
      phase.reveal!

      expect(game.seat_history.map(&:kind)).to eq([ :position_edit ])
    end
  end

  describe "in a game that is over" do
    before do
      owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: owned)
    end

    it "raises Game::Over, and records and changes nothing" do
      before = [ game.phases.last.reload.position, PositionEdit.count ]

      expect { game.edit_position!(1, DATE) }.to raise_error(Game::Over)
      expect([ game.phases.last.reload.position, PositionEdit.count ]).to eq(before)
    end

    it "refuses a reissue with Game::Over, and leaves the seat and the history as they were" do
      digest = france.token_digest

      expect { game.reissue_seat!(france) }.to raise_error(Game::Over)
      expect([ france.reload.token_digest, Reissue.count ]).to eq([ digest, 0 ])
    end
  end

  describe "#board_cleared_at" do
    it "is the time of the latest edit that moved units, or nil" do
      expect(game.board_cleared_at(phase)).to be_nil

      first = Time.current.change(usec: 0)
      travel_to(first) { game.edit_position!(1, OWNER) }
      expect(game.board_cleared_at(phase)).to be_nil

      travel_to(first + 1.minute) { game.edit_position!(1, ADD) }
      travel_to(first + 2.minutes) { game.edit_position!(1, DATE) }
      expect(game.board_cleared_at(phase)).to eq(first + 1.minute)

      travel_to(first + 3.minutes) { game.edit_position!(1, REMOVE) }
      expect(game.board_cleared_at(phase)).to eq(first + 3.minutes)
    end
  end
end
