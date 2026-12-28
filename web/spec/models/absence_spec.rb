require "rails_helper"
require_relative "../support/results_fixtures"

# What a revealed phase says about each absent or host-entered power, read from the
# stored result, the seats and who submitted, with the real engine making the results.
RSpec.describe Absence do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:owned) { { kie: :germany, mun: :germany, war: :germany } }

  def notes_of(phase) = Absence.new(phase.reload).notes

  def hold_json(power, at) = json_of(rules_order(:hold, power, at))

  describe "a movement phase" do
    let(:units) { [ %i[france army par], %i[france army mar], %i[turkey fleet ank], %i[russia army mos] ] }

    it "notes a power nobody held whose units held by default, and not a held seat that submitted with no orders" do
      france, = game.take_seat!("france")
      game.open_phase.update_columns(position: rules_position(units: units))
      france.save_orders!(game.open_phase, {}, submit: true)
      phase = game.open_phase.tap(&:reveal!)

      notes = notes_of(phase)
      expect(notes["turkey"]).to have_attributes(kind: :nobody, defaults: :held)
      expect(notes["russia"]).to have_attributes(kind: :nobody, defaults: :held)
      expect(notes).not_to have_key("france")
    end

    it "notes a held seat that had no submission and no order as having sent no orders" do
      game.take_seat!("france")
      phase = reveal_position!(game, units: units, orders: [])

      expect(notes_of(phase)["france"]).to have_attributes(kind: :silent, defaults: :held)
    end

    it "does not note a held seat that saved an order and did not submit" do
      france, = game.take_seat!("france")
      game.open_phase.update_columns(position: rules_position(units: units))
      france.save_orders!(game.open_phase, { "par" => hold_json(:france, :par) })
      phase = game.open_phase.tap(&:reveal!)

      expect(notes_of(phase)).not_to have_key("france")
    end

    it "does not note a power with no units" do
      phase = reveal_position!(game, units: units, orders: [])

      expect(notes_of(phase)).not_to have_key("germany")
      expect(notes_of(phase).keys).to match_array(%w[france turkey russia])
    end

    # The app refuses to save an order that fails the engine's check, so the void order is fed to the real engine directly: Absence reads
    # whatever stored result it is given, from any release of the gem.
    it "counts a submitted order the engine found void as sent, so a held seat is not called silent" do
      game.take_seat!("france")
      position = rules_position(units: units)
      result = RulesEngine.adjudicate(position, [ move(:france, :par, :mos) ]) # an army in Paris cannot reach Moscow
      phase = revealed_phase_with_result(game, result, position: position)

      void = result.to_h["outcomes"].find { |outcome| outcome.dig("order", "at") == "par" }
      expect(void).to include("submitted" => true, "result" => "void")
      expect(notes_of(phase)).not_to have_key("france")
      expect(notes_of(phase)["turkey"]).to have_attributes(kind: :nobody)
    end

    it "says nobody held a power that a player took after the reveal, by join and by reissue" do
      phase = reveal_position!(game, units: units, orders: [])
      game.take_seat!("turkey")
      unheld = game.seats.create!(power: "russia")
      game.reissue_seat!(unheld)

      expect(notes_of(phase)).to include("turkey" => have_attributes(kind: :nobody), "russia" => have_attributes(kind: :nobody))
    end

    it "follows a stored adjudication that was replaced" do
      phase = reveal_position!(game, units: units, orders: [])
      expect(notes_of(phase)).to have_key("turkey")

      replaced = phase.adjudication.to_h.merge("outcomes" => [ { "order" => { "format" => 1, "type" => "hold", "power" => "turkey", "at" => "ank" }, "result" => "held", "submitted" => true, "dislodged" => false } ])
      phase.update_columns(adjudication: RulesEngine.load_adjudication(replaced))
      expect(notes_of(phase)["turkey"]).to have_attributes(kind: :host)
    end

    it "gives no notes when every power was held and submitted" do
      %w[france turkey russia].each { |power| game.take_seat!(power) }
      game.open_phase.update_columns(position: rules_position(units: units))
      # England has no unit in this position, so it has nothing to submit and is given no note.
      game.seats.reject { |seat| seat.power == "england" }.each { |seat| seat.save_orders!(game.open_phase, {}, submit: true) }
      phase = game.open_phase.tap(&:reveal!)

      expect(notes_of(phase)).to eq({})
    end

    it "refuses an open phase" do
      expect { Absence.new(game.open_phase) }.to raise_error(ArgumentError)
    end
  end

  describe "a retreat phase" do
    let(:dislodged) { [ %i[austria army vie boh] ] }

    it "notes an absent power's dislodged unit as disbanded" do
      phase = reveal_position!(game, units: [ %i[germany army vie] ], orders: [], phase: "retreat", dislodged: dislodged)

      expect(notes_of(phase)["austria"]).to have_attributes(kind: :nobody, defaults: :disbanded)
    end

    it "notes a held seat that sent nothing, and not a power with nothing dislodged" do
      game.take_seat!("austria")
      phase = reveal_position!(game, units: [ %i[germany army vie] ], orders: [], phase: "retreat", dislodged: dislodged)

      expect(notes_of(phase).keys).to eq([ "austria" ])
      expect(notes_of(phase)["austria"]).to have_attributes(kind: :silent, defaults: :disbanded)
    end
  end

  describe "an adjustment phase" do
    it "notes an absent power owed two builds with the count it was entitled to" do
      phase = reveal_position!(game, units: [ %i[germany army pru] ], orders: [], season: "fall", phase: "adjustment", ownership: owned)

      expect(notes_of(phase)["germany"]).to have_attributes(kind: :nobody, defaults: :builds, count: 2)
    end

    it "counts one build as one" do
      phase = reveal_position!(game, units: [ %i[germany army pru] ], orders: [], season: "fall", phase: "adjustment", ownership: { kie: :germany, mun: :germany })

      expect(notes_of(phase)["germany"]).to have_attributes(defaults: :builds, count: 1)
    end

    it "notes an absent power owed two disbands" do
      phase = reveal_position!(game, units: [ %i[france army par], %i[france army mar], %i[france army bre] ], orders: [],
                                    season: "fall", phase: "adjustment", ownership: { par: :france })

      expect(notes_of(phase)["france"]).to have_attributes(kind: :nobody, defaults: :disbands, count: 2)
    end

    it "does not note a power owed a build with no free home center: it has nothing to order" do
      crowded = { ber: :germany, kie: :germany, mun: :germany, war: :germany }
      units = [ %i[germany army ber], %i[germany army kie], %i[germany army mun] ]
      phase = reveal_position!(game, units: units, orders: [], season: "fall", phase: "adjustment", ownership: crowded)

      duties = Duties.for(phase.position, "germany")
      expect([ duties.builds_due, duties.idle? ]).to eq([ 1, true ])
      expect(notes_of(phase)).not_to have_key("germany")
    end

    it "does not note a held seat that submitted with no build" do
      germany, = game.take_seat!("germany")
      game.open_phase.update_columns(position: rules_position(units: [ %i[germany army pru] ], season: "fall", phase: "adjustment", ownership: owned))
      germany.save_orders!(game.open_phase, {}, submit: true)
      phase = game.open_phase.tap(&:reveal!)

      expect(notes_of(phase)).to eq({})
    end
  end

  describe "orders the host entered for a power nobody held" do
    let(:units) { [ %i[france army par], %i[france army mar] ] }

    def step_in(power) = game.step_in!(game.open_phase, power, unheld: true).row.seat

    it "is the host's when the host saved a legal order and did not submit" do
      france = step_in("france")
      game.open_phase.update_columns(position: rules_position(units: units))
      france.save_orders!(game.open_phase, { "par" => hold_json(:france, :par) })
      phase = game.open_phase.tap(&:reveal!)

      expect(notes_of(phase)["france"]).to have_attributes(kind: :host)
    end

    it "is the host's when the host submitted in full, and still after the seat was reissued to a player" do
      france = step_in("france")
      phase = reveal_position!(game, units: units, orders: [ [ :hold, :france, :par ], [ :hold, :france, :mar ] ])
      game.reissue_seat!(france)

      expect(notes_of(phase)["france"]).to have_attributes(kind: :host)
    end

    it "is the host's when the host submitted with nothing, and the power was owed builds" do
      germany = step_in("germany")
      game.open_phase.update_columns(position: rules_position(units: [ %i[germany army pru] ], season: "fall", phase: "adjustment", ownership: owned))
      germany.save_orders!(game.open_phase, {}, submit: true)
      phase = game.open_phase.tap(&:reveal!)

      expect(notes_of(phase)["germany"]).to have_attributes(kind: :host)
    end

    it "is the host's for a movement power with no units when the host submitted for it" do
      france = step_in("france")
      game.open_phase.update_columns(position: rules_position(units: [ %i[turkey fleet ank] ]))
      # A stored phase can hold a submission for a power with no unit, which can't be made now; its note still has to read.
      france.submissions.create!(phase_id: game.open_phase.id)
      phase = game.open_phase.tap(&:reveal!)

      expect(notes_of(phase)["france"]).to have_attributes(kind: :host)
    end

    it "is nobody's when the host stepped in, entered nothing and did not submit, and it stays so after a reissue" do
      france = step_in("france")
      phase = reveal_position!(game, units: units, orders: [])
      expect(notes_of(phase)["france"]).to have_attributes(kind: :nobody, defaults: :held)

      game.reissue_seat!(france)
      expect(notes_of(phase)["france"]).to have_attributes(kind: :nobody)
    end
  end

  describe "the final phase of a won game" do
    it "still notes an absent power, from the result that ended the game" do
      centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
      phase = reveal_position!(game, units: [ %i[germany army vie] ], orders: [], season: "fall", phase: "retreat",
                                     dislodged: [ %i[austria army vie boh] ], ownership: centers.to_h { |center| [ center, :england ] })

      expect(game).to be_over
      expect(notes_of(phase)["austria"]).to have_attributes(kind: :nobody, defaults: :disbanded)
    end
  end

  describe "#note_for" do
    it "reads a note by power, as a string or a symbol" do
      phase = reveal_position!(game, units: [ %i[turkey fleet ank] ], orders: [])
      absence = Absence.new(phase)

      expect(absence.note_for(:turkey)).to eq(absence.notes["turkey"])
      expect(absence.note_for("germany")).to be_nil
    end
  end
end
