require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe Phase do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }

  # A real adjudication, to make a phase look revealed without any reveal code (the reveal itself is tested elsewhere).
  def adjudication = RulesEngine.adjudicate(RulesEngine.starting_position, [])

  def reveal_directly(phase)
    phase.update_columns(adjudication: adjudication, revealed_at: Time.current)
  end

  # The over game's signed stream name and the channel's comparison both use this, and the history page writes the same second
  # (docs/behavior/live-updates.md, "The reveal refresh").
  describe "#reveal_stamp" do
    let(:phase) { game.current_phase }

    it "is nil while the phase is open" do
      expect(phase.reveal_stamp).to be_nil
    end

    it "cuts the reveal time to whole seconds, never rounding up, as the history page's ISO 8601 time does" do
      reveal_directly(phase)
      phase.update_columns(revealed_at: Time.utc(2026, 7, 1, 12, 30, 59.999999r))
      phase.reload

      expect(phase.revealed_at.usec).to eq(999_999) # the fraction is stored, so there is something to cut
      expect(phase.reveal_stamp).to eq(Time.utc(2026, 7, 1, 12, 30, 59).to_i.to_s)
      expect(phase.reveal_stamp).to eq(Time.iso8601(phase.revealed_at.utc.iso8601).to_i.to_s)
    end
  end

  describe "a new game" do
    it "has exactly one open phase with the starting position" do
      expect(game.phases.count).to eq(1)
      phase = game.current_phase
      expect(phase.number).to eq(1)
      expect(phase.position).to eq(RulesEngine.starting_position)
      expect(phase).to be_open
      expect(phase.title).to eq("Spring 1901 · Movement")
    end
  end

  describe "what the database refuses" do
    it "refuses a second open phase for a game" do
      expect { game.phases.create!(number: 2, position: RulesEngine.starting_position) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "refuses a repeated number" do
      reveal_directly(game.current_phase)
      expect { game.phases.create!(number: 1, position: RulesEngine.starting_position) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "refuses a revealed time without an adjudication" do
      expect { game.current_phase.update_columns(revealed_at: Time.current) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "refuses an adjudication without a revealed time" do
      phase = game.current_phase
      expect { phase.update_columns(adjudication: adjudication) }.to raise_error(ActiveRecord::CheckViolation)
    end
  end

  describe "the current phase and the history" do
    it "lists revealed phases oldest first and returns the open phase that follows" do
      first = game.current_phase
      reveal_directly(first)
      second = game.phases.create!(number: 2, position: RulesEngine.starting_position)
      reveal_directly(second)
      third = game.phases.create!(number: 3, position: RulesEngine.starting_position)

      expect(game.history.map(&:number)).to eq([ 1, 2 ])
      expect(game.current_phase).to eq(third)
    end
  end

  describe "#pending" do
    it "names every power, and says which have a seat" do
      pending = game.current_phase.pending

      expect(pending.map(&:power)).to eq(RulesEngine.powers.map { |power| power.id.to_s })
      expect(pending.select(&:seated).map(&:power)).to eq([ "england" ])
    end

    it "leaves out a power whose seat has submitted" do
      france, = game.take_seat!("france")
      phase = game.current_phase
      Submission.create!(phase: phase, seat: france)

      expect(phase.pending.map(&:power)).not_to include("france")
      expect(phase.pending.map(&:power)).to include("england")
    end
  end

  describe "#pending, held and stepped in" do
    let(:phase) { game.current_phase }

    it "reads an unheld seat as not seated, and says whether the host stepped into the power in this phase" do
      turkey = game.seats.create!(power: "turkey") # an unheld seat: no token, no held_since
      game.take_seat!("france")
      entry = ->(power) { phase.pending.find { |row| row.power == power } }

      expect(entry.call("turkey")).to eq(Phase::Pending.new(power: "turkey", seated: false, stepped_in: false))
      expect(entry.call("italy")).to eq(Phase::Pending.new(power: "italy", seated: false, stepped_in: false)) # no seat at all
      expect(entry.call("france")).to eq(Phase::Pending.new(power: "france", seated: true, stepped_in: false))

      StepIn.record!(phase: phase, seat: turkey)

      expect(entry.call("turkey")).to eq(Phase::Pending.new(power: "turkey", seated: false, stepped_in: true))
      expect(entry.call("italy").stepped_in).to be(false)
    end

    it "leaves out an unheld seat whose orders the host submitted" do
      turkey = game.seats.create!(power: "turkey")
      turkey.save_orders!(phase, {}, submit: true)

      expect(phase.pending.map(&:power)).not_to include("turkey")
      expect(phase.submitted_seat_ids).to include(turkey.id)
    end
  end

  describe "#pending with a retreat phase" do
    it "leaves out the powers with nothing to order" do
      phase = game.current_phase
      phase.update_columns(position: rules_position(units: [ [ :germany, :army, :par ] ], phase: "retreat", dislodged: [ [ :england, :army, :lon, :nth ] ]))

      expect(phase.reload.pending.map(&:power)).to eq([ "england" ])
    end

    it "leaves out an idle power that nobody holds, and keeps a vacant power that has something to order" do
      phase = game.current_phase
      phase.update_columns(position: rules_position(units: [ [ :germany, :army, :par ] ], phase: "retreat", dislodged: [ [ :france, :army, :lon, :nth ] ]))

      expect(phase.reload.pending).to eq([ Phase::Pending.new(power: "france", seated: false, stepped_in: false) ])
    end
  end

  describe "#seat_statuses" do
    let(:phase) { game.current_phase }

    it "gives seven statuses in the gem's power order, none submitted at the start" do
      statuses = phase.seat_statuses

      expect(statuses.map(&:power)).to eq(RulesEngine.powers.map { |power| power.id.to_s })
      expect(statuses.size).to eq(7)
      expect(statuses.map(&:submitted)).to all(be(false))
    end

    it "marks a seat that has submitted, and a power nobody holds is not submitted" do
      Submission.create!(phase: phase, seat: game.seats.find_by(power: "england"))

      by_power = phase.seat_statuses.to_h { |status| [ status.power, status.submitted ] }
      expect(by_power["england"]).to be(true)
      expect(by_power.except("england").values).to all(be(false))
    end

    # Only England has a dislodged unit, and it has somewhere to go; the other six have nothing to order.
    def retreat_phase!
      phase.update_columns(position: rules_position(units: [ [ :germany, :army, :par ] ], phase: "retreat", dislodged: [ [ :england, :army, :lon, :nth ] ]))
      phase.reload
    end

    it "marks no power idle in a movement phase where every power has a unit" do
      expect(phase.seat_statuses.map(&:idle)).to all(be(false))
    end

    it "reads Nothing to do, not Absent, for a movement power with no units, and does not wait for it" do
      phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ] ]))
      phase.reload

      statuses = phase.seat_statuses.to_h { |status| [ status.power, status ] }

      expect(statuses.fetch("france")).to have_attributes(idle: true, absent: false)
      expect(statuses.fetch("england")).to have_attributes(idle: false)
      expect(phase.pending.map(&:power)).to eq([ "england" ])
    end

    it "marks the powers with nothing to order idle in a retreat phase, and England with a retreat not" do
      retreat_phase!

      by_power = phase.seat_statuses.to_h { |status| [ status.power, status.idle ] }
      expect(by_power.fetch("england")).to be(false)
      expect(by_power.except("england").values).to all(be(true))
    end

    it "reads idle from the position alone, so a submission does not change it" do
      retreat_phase!
      Submission.create!(phase: phase, seat: game.seats.find_by(power: "england"))

      statuses = phase.seat_statuses.to_h { |status| [ status.power, status ] }
      expect(statuses.fetch("england").submitted).to be(true)
      expect(statuses.fetch("england").idle).to be(false)
      expect(statuses.except("england").values.map(&:idle)).to all(be(true))
    end

    it "is waited for exactly when its row reads Not submitted" do
      rows = [ Phase::Status.new(power: "a", submitted: false), Phase::Status.new(power: "b", submitted: true),
               Phase::Status.new(power: "c", submitted: false, idle: true), Phase::Status.new(power: "d", submitted: false, absent: true) ]

      expect(rows.map(&:waited?)).to eq([ true, false, false, false ])
    end

    it "builds a status without an idle flag as not idle" do
      expect(Phase::Status.new(power: "england", submitted: true).idle).to be(false)
    end

    it "reads seats and submissions only, never an order" do
      source = File.read(Rails.root.join("app/models/phase.rb"))[/def seat_statuses.*?\n  end\n/m]

      expect(source).to be_present
      expect(source).not_to match(/saved_orders?|SavedOrder|orders_for/i)
    end
  end
end
