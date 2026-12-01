require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 022 FR-2, FR-3, FR-5, D4: the rules for saving orders and submitting, with no HTTP.
# England starts with a fleet in LON, a fleet in EDI and an army in LVP.
RSpec.describe Seat, "saving orders" do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:seat) { game.seats.find_by(power: "england") }
  let(:phase) { game.current_phase }
  let(:hold_lon) { rules_order(:hold, :england, :lon) }
  let(:nth_from_lon) { move(:england, :lon, :nth) }
  let(:yor_from_lvp) { move(:england, :lvp, :yor) }

  def save(entries, submit: false) = seat.save_orders!(phase, entries, submit: submit)

  def refusal_of(entries)
    save(entries)
    raise "no refusal"
  rescue Seat::Refusal => error
    error.message
  end

  describe "saving (AC-2.1, AC-2.10)" do
    it "stores one order per unit with the seat and the phase, and says it changed" do
      result = save({ "lon" => json_of(nth_from_lon), "lvp" => json_of(yor_from_lvp) })

      expect(result).to eq(Seat::Saved.new(changed: true, submitted: false))
      expect(seat.orders_for(phase)).to eq({ "lon" => nth_from_lon, "lvp" => yor_from_lvp })
      expect(SavedOrder.where(seat_id: seat.id, phase_id: phase.id).pluck(:province)).to match_array(%w[lon lvp])
    end
  end

  describe "what is refused, in the order the rules check it (FR-2)" do
    it "refuses a key that is not a province, without echoing it (AC-2.5)" do
      expect(refusal_of({ "xyz" => json_of(hold_lon) })).to eq("That order couldn't be read.")
      expect(refusal_of({ "../x" => json_of(hold_lon) })).to eq("That order couldn't be read.")
    end

    it "refuses a province where the seat has no unit, whether empty or held by another power (AC-2.2)" do
      expect(refusal_of({ "par" => json_of(rules_order(:hold, :france, :par)) })).to eq("You have no unit in PAR.")
      expect(refusal_of({ "bel" => json_of(rules_order(:hold, :england, :bel)) })).to eq("You have no unit in BEL.")
    end

    it "checks the unit before it reads the order" do
      expect(refusal_of({ "par" => "not json at all" })).to eq("You have no unit in PAR.")
    end

    it "refuses text that is not an order (AC-2.5)" do
      [ "not json", "[]", "7", "null", "{}", '{"format":1,"type":"hold","power":"england"}',
        '{"format":2,"type":"hold","power":"england","at":"lon"}' ].each do |text|
        expect(refusal_of({ "lon" => text })).to eq("That order couldn't be read."), text
      end
    end

    it "refuses an order posted under one province that names another (AC-2.6)" do
      expect(refusal_of({ "lon" => json_of(rules_order(:hold, :england, :edi)) })).to eq("That order couldn't be read.")
    end

    it "refuses an order in another power's name, even for England's own unit (AC-2.3)" do
      expect(refusal_of({ "lon" => json_of(rules_order(:hold, :france, :lon)) })).to eq("That order isn't for your power.")
    end

    it "refuses an illegal order with the reason in words, naming the unit (AC-2.4)" do
      expect(refusal_of({ "lon" => json_of(move(:england, :lon, :bel)) })).to eq("The fleet in LON can't reach there.")
      expect(refusal_of({ "lvp" => json_of(move(:england, :lvp, :lvp)) })).to eq("The army in LVP can't be ordered to its own province.")
    end

    it "stores nothing when any one entry is refused (all or nothing)" do
      expect { save({ "lon" => json_of(nth_from_lon), "lvp" => json_of(move(:england, :lvp, :par)) }) }.to raise_error(Seat::Refusal)

      expect(SavedOrder.count).to eq(0)
    end
  end

  describe "the sentences (FR-5)" do
    it "has one for every reason the gem reports, each reading as a sentence, and each about the unit unless it names none (spec 045 AC-4.3)" do
      with_unit = %i[foreign_unit own_province not_reachable coast_not_allowed coast_required coast_unreachable not_army
                     not_adjacent no_convoy_route same_province no_unit move_impossible not_fleet_at_sea bad_endpoints not_on_chain
                     attacker_province standoff]
      without_unit = %i[no_such_unit wrong_phase occupied no_builds_due not_home_center center_not_owned fleet_not_allowed no_disbands_due
                        too_many_builds too_many_disbands]
      counted = %i[too_many_builds too_many_disbands] # these two take %{things}, a count with its noun
      expect(Seat::REASONS.keys).to match_array(with_unit + without_unit)
      expect(Seat::REASONS.size).to eq(27)

      (with_unit + without_unit).each do |reason|
        sentence = format(Seat::REASONS.fetch(reason), unit: "the army in LON", Unit: "The army in LON", things: "2 builds")
        expect(sentence).to match(/\A[A-Z].*\.\z/), "#{reason}: #{sentence}"
        expect(sentence).not_to include("%{"), reason.to_s
        expect(sentence).to include("army in LON") if with_unit.include?(reason)
        expect(Seat::REASONS.fetch(reason)).not_to include("%{") if without_unit.include?(reason) && !counted.include?(reason) # names no unit: nothing to fill in
      end
      expect(Seat::REASONS.fetch(:wrong_phase)).to eq("That kind of order can't be given in this phase.")
      expect(Seat::REASONS.fetch(:wrong_phase)).not_to match(/movement/i)
    end

    it "refuses a build order in a movement phase with the phase sentence and stores nothing (spec 045 AC-4.4)" do
      build = rules_order(:build, :england, :lon, unit_type: "army", coast: nil)

      expect(refusal_of({ "lon" => json_of(build) })).to eq(Seat::REASONS.fetch(:wrong_phase))
      expect(SavedOrder.count).to eq(0)
    end

    it "falls back to a plain sentence for a reason it does not know" do
      allow(RulesEngine).to receive(:check).and_return(Struct.new(:legal, :reasons).new(false, [ :something_new ]))

      expect(refusal_of({ "lon" => json_of(hold_lon) })).to eq("That order isn't legal.")
    end
  end

  describe "the sentences that name a unit read right for a move, a retreat and a build (spec 046 D13, AC-2.7)" do
    phrases = { move: "the fleet in STP", retreat: "the dislodged fleet in STP", build: "a fleet in STP" }

    def words(reason, phrase) = format(Seat::REASONS.fetch(reason), unit: phrase, Unit: phrase.upcase_first)

    it "names the unit in each of the three phrases and says nothing about moving" do
      expect(phrases.transform_values { |phrase| words(:coast_required, phrase) }).to eq(
        move: "The fleet in STP must name a coast.", retreat: "The dislodged fleet in STP must name a coast.", build: "A fleet in STP must name a coast."
      )
      expect(phrases.transform_values { |phrase| words(:coast_not_allowed, phrase) }).to eq(
        move: "The fleet in STP can't name a coast.", retreat: "The dislodged fleet in STP can't name a coast.", build: "A fleet in STP can't name a coast."
      )
    end

    it "says there is no such unit without naming one, so it is true in every phase" do
      sentences = phrases.values.map { |phrase| words(:no_such_unit, phrase) }

      expect(sentences.uniq).to eq([ "There is no such unit to order." ])
    end
  end

  describe "changing orders (AC-2.7 to AC-2.9)" do
    before { save({ "lon" => json_of(nth_from_lon), "lvp" => json_of(yor_from_lvp) }) }

    it "clears an order with a blank value, and says it changed" do
      expect(save({ "lon" => "" }).changed).to be(true)

      expect(seat.orders_for(phase).keys).to eq([ "lvp" ])
    end

    it "says nothing changed when a blank clears nothing" do
      expect(save({ "edi" => "" }).changed).to be(false)
    end

    it "replaces an order, so the unit still has exactly one" do
      eng = move(:england, :lon, :eng)
      save({ "lon" => json_of(eng) })

      expect(seat.orders_for(phase)["lon"]).to eq(eng)
      expect(SavedOrder.where(seat_id: seat.id, province: "lon").count).to eq(1)
    end

    it "leaves the units that were not named alone (a partial update)" do
      save({ "lon" => json_of(hold_lon) })

      expect(seat.orders_for(phase)["lvp"]).to eq(yor_from_lvp)
    end

    it "says nothing changed when the same order is saved again" do
      expect(save({ "lon" => json_of(nth_from_lon) }).changed).to be(false)
    end
  end

  describe "submitting (AC-3.1 to AC-3.5)" do
    it "records a submission, with orders or with none" do
      expect(save({}, submit: true)).to eq(Seat::Saved.new(changed: false, submitted: true))
      expect(seat.submitted?(phase)).to be(true)
    end

    it "saves the orders first, then records the submission" do
      save({ "lon" => json_of(hold_lon) }, submit: true)

      expect(seat.orders_for(phase).keys).to eq([ "lon" ])
      expect(seat.submitted?(phase)).to be(true)
    end

    it "puts a submitted seat back to not submitted when an order changes or is cleared (AC-3.2)" do
      save({ "lon" => json_of(hold_lon) }, submit: true)

      expect(save({ "lon" => json_of(nth_from_lon) }).submitted).to be(false)
      save({}, submit: true)
      expect(save({ "lon" => "" }).submitted).to be(false)
      expect(seat.submitted?(phase)).to be(false)
    end

    it "keeps the submission when nothing changes (AC-3.3)" do
      save({ "lon" => json_of(hold_lon) }, submit: true)

      expect(save({ "lon" => json_of(hold_lon) })).to eq(Seat::Saved.new(changed: false, submitted: true))
    end

    it "records one submission however often it is sent (AC-3.4)" do
      2.times { save({}, submit: true) }

      expect(Submission.where(seat_id: seat.id).count).to eq(1)
    end

    it "records nothing when an order in the same request is refused (AC-3.5)" do
      expect { save({ "lon" => json_of(move(:england, :lon, :bel)) }, submit: true) }.to raise_error(Seat::Refusal)

      expect(seat.submitted?(phase)).to be(false)
      expect(SavedOrder.count).to eq(0)
    end

    it "never locks: a submitted seat can keep editing (AC-3.6)" do
      save({}, submit: true)

      expect { save({ "lon" => json_of(hold_lon) }) }.not_to raise_error
    end
  end

  describe "when the phase is no longer open (FR-6)" do
    it "refuses, and stores nothing" do
      phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)

      expect { save({ "lon" => json_of(hold_lon) }, submit: true) }.to raise_error(Phase::Revealed)

      expect(SavedOrder.count).to eq(0)
      expect(Submission.count).to eq(0)
    end
  end

  describe "when the seat was reissued while the save was running (FR-2, D9)" do
    it "refuses with Stale and stores nothing" do
      stale = Seat.find(seat.id)
      Seat.find(seat.id).update!(token_digest: Token.digest(Token.generate))

      expect { stale.save_orders!(phase, { "lon" => json_of(hold_lon) }) }.to raise_error(Seat::Stale)
      expect(SavedOrder.count).to eq(0)
    end
  end

  describe "#clear_orders! on a phase that is no longer open" do
    it "raises and removes nothing, so a reveal that slipped in cannot be undone by a reissue" do
      save({ "lon" => json_of(hold_lon) }, submit: true)
      phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)

      expect { seat.clear_orders!(Phase.find(phase.id)) }.to raise_error(Phase::Revealed)
      expect(SavedOrder.count).to eq(1)
      expect(Submission.count).to eq(1)
    end
  end

  describe "a blank value (finding: the key is still checked)" do
    it "refuses a key that is not a province, or a province where the seat has no unit, even when the value is blank" do
      expect(refusal_of({ "zzz" => "" })).to eq("That order couldn't be read.")
      expect(refusal_of({ "par" => "" })).to eq("You have no unit in PAR.")
      expect(refusal_of({ "lon" => "", "par" => "" })).to eq("You have no unit in PAR.")
      expect(SavedOrder.count).to eq(0)
    end
  end

  describe "#ordered_count" do
    it "counts the seat's saved orders for the phase without reading them" do
      save({ "lon" => json_of(hold_lon), "lvp" => json_of(yor_from_lvp) })

      expect(seat.ordered_count(phase)).to eq(2)
      expect(game.take_seat!("france").first.ordered_count(phase)).to eq(0)
    end
  end

  describe "#clear_orders!" do
    it "deletes the seat's orders and its submission for the phase, and no one else's" do
      other, = game.take_seat!("france")
      save({ "lon" => json_of(hold_lon) }, submit: true)
      other.save_orders!(phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)

      seat.clear_orders!(phase)

      expect(seat.orders_for(phase)).to be_empty
      expect(seat.submitted?(phase)).to be(false)
      expect(other.orders_for(phase).keys).to eq([ "par" ])
      expect(other.submitted?(phase)).to be(true)
    end
  end

  # Spec 046 Story 2, Story 4. England has a dislodged army in LON, whose attacker came from YOR, so WAL is its one way out. A French
  # army stands in BRE, and a dislodged Austrian army in VIE is not England's to order.
  describe "in a retreat phase (spec 046 D5, D7, D13)" do
    let(:units) { [ [ :germany, :army, :lon ], [ :france, :army, :bre ], [ :germany, :army, :bud ] ] }
    let(:dislodged) { [ [ :england, :army, :lon, :yor ], [ :austria, :army, :vie, :boh ] ] }
    let(:standoffs) { [] }

    before do
      phase.update_columns(position: rules_position(units: units, phase: "retreat", dislodged: dislodged, standoffs: standoffs))
      phase.reload
    end

    let(:retreat_to_wal) { rules_order(:retreat, :england, :lon, destination: { "province" => "wal", "coast" => nil }) }
    let(:disband_lon) { rules_order(:disband, :england, :lon) }

    it "saves a retreat under the dislodged unit's province and says it changed" do
      result = save({ "lon" => json_of(retreat_to_wal) })

      expect(result).to eq(Seat::Saved.new(changed: true, submitted: false))
      expect(seat.orders_for(phase)).to eq({ "lon" => retreat_to_wal })
    end

    it "saves a disband the same way, and a blank clears it" do
      save({ "lon" => json_of(disband_lon) })
      expect(seat.orders_for(phase)).to eq({ "lon" => disband_lon })

      expect(save({ "lon" => "" }).changed).to be(true)
      expect(seat.orders_for(phase)).to be_empty
    end

    it "refuses a retreat to the province the attacker came from, naming the dislodged unit, and saves nothing" do
      order = rules_order(:retreat, :england, :lon, destination: { "province" => "yor", "coast" => nil })

      expect(refusal_of({ "lon" => json_of(order) })).to eq("The dislodged army in LON can't retreat to the province its attacker came from.")
      expect(SavedOrder.count).to eq(0)
    end

    it "refuses a retreat to an occupied province with its sentence" do
      occupied = rules_position(units: units + [ [ :france, :army, :wal ] ], phase: "retreat", dislodged: dislodged)
      phase.update_columns(position: occupied)

      expect(refusal_of({ "lon" => json_of(retreat_to_wal) })).to eq("A unit already stands there.")
      expect(SavedOrder.count).to eq(0)
    end

    context "with a standoff in WAL" do
      let(:standoffs) { [ :wal ] }

      it "refuses a retreat to the province a standoff left empty" do
        expect(refusal_of({ "lon" => json_of(retreat_to_wal) })).to eq("The dislodged army in LON can't retreat to a province left empty by a standoff.")
        expect(SavedOrder.count).to eq(0)
      end
    end

    it "refuses an order for another power's dislodged unit, and for a unit that was not dislodged, in words about retreating" do
      expect(refusal_of({ "vie" => json_of(rules_order(:disband, :england, :vie)) })).to eq("No unit of yours is waiting to retreat from VIE.")
      expect(refusal_of({ "bre" => json_of(rules_order(:hold, :england, :bre)) })).to eq("No unit of yours is waiting to retreat from BRE.")
      expect(refusal_of({ "xyz" => json_of(disband_lon) })).to eq("That order couldn't be read.")
      expect(SavedOrder.count).to eq(0)
    end

    it "refuses a movement order for the dislodged unit with the phase sentence" do
      expect(refusal_of({ "lon" => json_of(move(:england, :lon, :wal)) })).to eq(Seat::REASONS.fetch(:wrong_phase))
      expect(refusal_of({ "lon" => json_of(rules_order(:hold, :england, :lon)) })).to eq(Seat::REASONS.fetch(:wrong_phase))
    end

    it "words a coast refusal about the dislodged unit" do
      fleet = rules_position(units: [ [ :france, :army, :bre ] ], phase: "retreat", dislodged: [ [ :england, :fleet, :mao, :iri ] ])
      phase.update_columns(position: fleet)
      order = rules_order(:retreat, :england, :mao, destination: { "province" => "spa", "coast" => nil })
      army = rules_position(units: [ [ :france, :army, :bre ] ], phase: "retreat", dislodged: [ [ :england, :army, :gas, :mar ] ])

      expect(refusal_of({ "mao" => json_of(order) })).to eq("The dislodged fleet in MAO must name a coast.")
      phase.update_columns(position: army)
      with_coast = rules_order(:retreat, :england, :gas, destination: { "province" => "spa", "coast" => "nc" })
      expect(refusal_of({ "gas" => json_of(with_coast) })).to eq("The dislodged army in GAS can't name a coast.")
    end

    it "withdraws the submission when a saved retreat is edited (AC-2.8)" do
      save({ "lon" => json_of(retreat_to_wal) }, submit: true)
      expect(seat.submitted?(phase)).to be(true)

      expect(save({ "lon" => json_of(disband_lon) }).submitted).to be(false)
      expect(seat.submitted?(phase)).to be(false)
    end

    it "lets a seat with a retreat to give submit, with or without an order" do
      expect(save({}, submit: true).submitted).to be(true)
    end
  end

  describe "a seat with nothing to order (spec 046 D7, AC-4.7)" do
    let(:quiet) { rules_position(units: [ [ :germany, :army, :lon ] ], phase: "retreat", dislodged: [ [ :france, :army, :par, :bur ] ]) }

    before do
      phase.update_columns(position: quiet)
      phase.reload
    end

    it "refuses a Submit with the sentence, creates no submission, and its status stays Nothing to do" do
      expect { save({}, submit: true) }.to raise_error(Seat::Refusal, "You have nothing to order in this phase.")

      expect(seat.submitted?(phase)).to be(false)
      expect(Submission.count).to eq(0)
      expect(phase.seat_statuses.find { |status| status.power == "england" }).to have_attributes(idle: true, submitted: false)
    end

    it "makes the refusal inside the lock, before anything is written" do
      expect { save({ "lon" => json_of(rules_order(:disband, :england, :lon)) }, submit: true) }
        .to raise_error(Seat::Refusal, "You have nothing to order in this phase.")

      expect(SavedOrder.count).to eq(0)
      expect(Submission.count).to eq(0)
    end

    it "does not tell the status stream anything when it refuses" do
      expect(game).not_to receive(:broadcast_seat_status)

      expect { save({}, submit: true) }.to raise_error(Seat::Refusal)
    end

    it "does not refuse a Submit in a movement phase, even for a seat with no unit" do
      phase.update_columns(position: rules_position(units: [ [ :france, :army, :par ] ]))

      expect(save({}, submit: true).submitted).to be(true)
    end

    it "does not refuse a save without a Submit for the reason, only for the key" do
      expect(refusal_of({ "par" => json_of(rules_order(:disband, :england, :par)) })).to eq("No unit of yours is waiting to retreat from PAR.")
    end
  end

  describe "an order whose unit is missing (spec 046 D13)" do
    it "refuses a hold, a move or a retreat with the no-unit sentence and never raises NoMethodError" do
      %i[hold move retreat disband].each do |type|
        order = type == :hold || type == :disband ? rules_order(type, :england, :lon) : move(:england, :lon, :nth)
        expect { seat.send(:read_order, phase, "lon", json_of(order), nil) }.to raise_error(Seat::Refusal, "You have no unit in LON."), type.to_s
      end
    end

    it "lets a build through without a unit, naming the unit to be built" do
      build = rules_order(:build, :england, :lon, unit_type: "fleet", coast: nil)
      phase.update_columns(position: rules_position(units: [], ownership: { lon: :england }, phase: "adjustment", season: "fall"))

      expect(seat.send(:read_order, phase.reload, "lon", json_of(build), nil)).to eq(build)
    end
  end

  describe "in an adjustment phase (spec 046 D5, D6, D13, AC-3.5, AC-3.7, AC-3.8)" do
    let(:game) { Game.start!(host: host_account, power: "russia").game }
    let(:seat) { game.seats.find_by(power: "russia") }
    let(:homes) { { mos: :russia, sev: :russia, stp: :russia, war: :russia } }
    let(:units) { [] }
    let(:owned) { homes }

    before do
      phase.update_columns(position: rules_position(units: units, ownership: owned, phase: "adjustment", season: "fall"))
      phase.reload
    end

    def build(province, type = "army", coast = nil) = rules_order(:build, :russia, province, unit_type: type, coast: coast)

    def disband(province) = rules_order(:disband, :russia, province)

    def duties = Duties.for(phase.reload.position, "russia")

    # Three units away from the home centers, so a power that holds its four home centers is owed one build with four free centers.
    context "with one build due" do
      let(:units) { [ [ :russia, :army, :pru ], [ :russia, :army, :gal ], [ :russia, :army, :ukr ] ] }

      it "is owed one build with four free home centers" do
        expect(duties).to have_attributes(builds_due: 1, build_provinces: %w[mos sev stp war])
      end

      it "saves a build under its home center, which needs no unit there, and says it changed" do
        result = save({ "mos" => json_of(build(:mos)) })

        expect(result).to eq(Seat::Saved.new(changed: true, submitted: false))
        expect(seat.orders_for(phase)).to eq({ "mos" => build(:mos) })
      end

      it "clears a saved build with a blank, and a blank where nothing is saved changes nothing" do
        save({ "mos" => json_of(build(:mos)) })

        expect(save({ "mos" => "" }).changed).to be(true)
        expect(seat.orders_for(phase)).to be_empty
        expect(save({ "war" => "" }).changed).to be(false)
      end

      it "refuses a key that is not a province" do
        expect(refusal_of({ "xyz" => json_of(build(:mos)) })).to eq("That order couldn't be read.")
      end

      it "withdraws the submission when a saved build is edited (AC-2.8)" do
        save({ "stp" => json_of(build(:stp)) }, submit: true)
        expect(seat.submitted?(phase)).to be(true)

        expect(save({ "stp" => json_of(build(:stp)) }).submitted).to be(true) # the same order: nothing changed
        expect(save({ "stp" => json_of(build(:stp, "fleet", "sc")) }).submitted).to be(false)
      end

      it "refuses a build for a second province with the sentence for one due, keeping the first (AC-3.5)" do
        save({ "mos" => json_of(build(:mos)) })

        expect(refusal_of({ "war" => json_of(build(:war)) })).to eq("You have only 1 build due.")
        expect(seat.orders_for(phase).keys).to eq([ "mos" ])
      end

      it "refuses two builds sent together and saves neither" do
        expect(refusal_of({ "mos" => json_of(build(:mos)), "war" => json_of(build(:war)) })).to eq("You have only 1 build due.")
        expect(SavedOrder.count).to eq(0)
      end

      it "does not count a build against the cap when the same request clears it" do
        save({ "mos" => json_of(build(:mos)) })

        expect(save({ "mos" => "", "war" => json_of(build(:war)) }).changed).to be(true)
        expect(seat.orders_for(phase).keys).to eq([ "war" ])
      end

      it "lets a swap of one build for another for the same province through" do
        save({ "stp" => json_of(build(:stp, "army")) })

        expect(save({ "stp" => json_of(build(:stp, "fleet", "sc")) }).changed).to be(true)
        expect(seat.orders_for(phase).keys).to eq([ "stp" ])
      end

      it "refuses a disband, since no disband is due" do
        expect(refusal_of({ "pru" => json_of(disband(:pru)) })).to eq("That power has no disbands due.")
      end
    end

    context "with two builds due" do
      let(:units) { [ [ :russia, :army, :pru ], [ :russia, :army, :gal ] ] }

      it "saves two and refuses a third" do
        save({ "mos" => json_of(build(:mos)), "war" => json_of(build(:war)) })

        expect(refusal_of({ "stp" => json_of(build(:stp)) })).to eq("You have only 2 builds due.")
        expect(seat.orders_for(phase).keys).to match_array(%w[mos war])
      end
    end

    context "with two disbands due" do
      let(:units) { [ [ :russia, :army, :mos ], [ :russia, :army, :sev ], [ :russia, :army, :war ] ] }
      let(:owned) { { mos: :russia } }

      it "saves a disband under the unit's province, and refuses one for a province with no unit of the seat's" do
        expect(duties).to have_attributes(disbands_due: 2, builds_due: 0)
        expect(save({ "war" => json_of(disband(:war)) }).changed).to be(true)
        expect(refusal_of({ "stp" => json_of(disband(:stp)) })).to eq("You have no unit in STP.")
      end

      it "refuses a third disband when two are due, naming the count, and saves nothing of the request (AC-3.7)" do
        entries = { "mos" => json_of(disband(:mos)), "sev" => json_of(disband(:sev)), "war" => json_of(disband(:war)) }

        expect(refusal_of(entries)).to eq("You have only 2 disbands due.")
        expect(SavedOrder.count).to eq(0)
      end

      it "counts disbands already saved, and lets a swap of one for another through" do
        save({ "mos" => json_of(disband(:mos)), "sev" => json_of(disband(:sev)) })

        expect(refusal_of({ "war" => json_of(disband(:war)) })).to eq("You have only 2 disbands due.")
        expect(save({ "mos" => "", "war" => json_of(disband(:war)) }).changed).to be(true)
        expect(seat.orders_for(phase).keys).to match_array(%w[sev war])
      end

      it "refuses a build, since none is due, with the gem's sentence" do
        expect(refusal_of({ "stp" => json_of(build(:stp)) })).to eq("That power has no builds due.")
      end

      it "refuses a movement order for the power's own unit with the phase sentence" do
        expect(refusal_of({ "mos" => json_of(rules_order(:hold, :russia, :mos)) })).to eq(Seat::REASONS.fetch(:wrong_phase))
      end

      it "refuses a disband for another power's unit as having no unit of the seat's" do
        phase.update_columns(position: rules_position(units: [ [ :russia, :army, :mos ], [ :germany, :army, :ber ] ], ownership: { mos: :russia, sev: :russia }, phase: "adjustment", season: "fall"))

        expect(refusal_of({ "ber" => json_of(disband(:ber)) })).to eq("You have no unit in BER.")
      end
    end

    describe "a build the gem refuses, each with its sentence (AC-3.8)" do
      let(:owned) { homes.merge(nwy: :russia, swe: :russia) }

      it "refuses a province that is not the power's home center" do
        expect(refusal_of({ "nwy" => json_of(build(:nwy)) })).to eq("A build must be in one of the power's own home centers.")
      end

      it "refuses a home center the power doesn't own now" do
        phase.update_columns(position: rules_position(units: [], ownership: owned.except(:war), phase: "adjustment", season: "fall"))

        expect(refusal_of({ "war" => json_of(build(:war)) })).to eq("That power doesn't own that supply center now.")
      end

      it "refuses an occupied home center" do
        phase.update_columns(position: rules_position(units: [ [ :russia, :army, :sev ] ], ownership: owned, phase: "adjustment", season: "fall"))

        expect(refusal_of({ "sev" => json_of(build(:sev)) })).to eq("A unit already stands there.")
      end

      it "refuses a fleet inland" do
        expect(refusal_of({ "mos" => json_of(build(:mos, "fleet")) })).to eq("A fleet can't be built there.")
      end

      it "refuses a fleet on a split coast with no coast, naming the unit to be built" do
        expect(refusal_of({ "stp" => json_of(build(:stp, "fleet")) })).to eq("A fleet in STP must name a coast.")
      end

      it "refuses a coast named for an army" do
        expect(refusal_of({ "stp" => json_of(build(:stp, "army", "sc")) })).to eq("An army in STP can't name a coast.")
      end

      it "saves nothing from a request that holds one refused build among legal ones" do
        expect { save({ "stp" => json_of(build(:stp, "army")), "nwy" => json_of(build(:nwy)) }) }.to raise_error(Seat::Refusal)

        expect(SavedOrder.count).to eq(0)
      end
    end
  end
end
