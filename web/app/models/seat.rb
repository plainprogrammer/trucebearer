# One power held by one phone. The token is never kept, only its digest (docs/behavior/access.md, "Seat tokens and cookies").
class Seat < ApplicationRecord
  belongs_to :game
  belongs_to :account, optional: true # the account that claimed this guest seat as a second way in (spec 044 D1); the token and cookie are untouched
  has_many :saved_orders, dependent: :destroy
  has_many :submissions, dependent: :destroy
  has_many :step_ins, dependent: :restrict_with_exception # the host's entries into this seat (spec 026): a record, never deleted except with a phase a reopening removes, where the reopening keeps a snapshot (spec 047 D2); the rows hold no order

  class Refusal < StandardError; end # the message is the sentence the player sees
  class Stale < StandardError; end # the seat's token digest changed while a save was running (spec 022 D9)

  # %{things} is a count with its noun: "1 build", "2 disbands" (spec 046 D6). %{unit} is a noun phrase for the unit the order is about, and %{Unit} the same with a capital: "the army in LON" for a move, "the
  # dislodged army in VIE" for a retreat and "a fleet in STP" for a build (spec 022 FR-5, spec 046 D13). A sentence that must be true
  # for all three says nothing of moving.
  REASONS = {
    wrong_phase: "That kind of order can't be given in this phase.", no_such_unit: "There is no such unit to order.",
    foreign_unit: "%{Unit} isn't yours.", own_province: "%{Unit} can't be ordered to its own province.",
    not_reachable: "%{Unit} can't reach there.", coast_not_allowed: "%{Unit} can't name a coast.",
    coast_required: "%{Unit} must name a coast.", coast_unreachable: "%{Unit} can't reach that coast.",
    not_army: "%{Unit} can't move by convoy; only an army can.", not_adjacent: "%{Unit} can't reach there by land.",
    no_convoy_route: "There is no convoy route for %{unit}.", same_province: "A support by %{unit} can't start and end in the same province.",
    no_unit: "There is no suitable unit for %{unit} to support or convoy.", move_impossible: "%{Unit} can't support that move: the unit there couldn't make it.",
    not_fleet_at_sea: "%{Unit} isn't a fleet at sea, so it can't convoy.", bad_endpoints: "%{Unit} can't convoy between those provinces.",
    not_on_chain: "%{Unit} isn't part of a convoy route for that move.",
    attacker_province: "%{Unit} can't retreat to the province its attacker came from.",
    occupied: "A unit already stands there.",
    standoff: "%{Unit} can't retreat to a province left empty by a standoff.",
    no_builds_due: "That power has no builds due.",
    not_home_center: "A build must be in one of the power's own home centers.",
    center_not_owned: "That power doesn't own that supply center now.",
    fleet_not_allowed: "A fleet can't be built there.",
    no_disbands_due: "That power has no disbands due.",
    too_many_builds: "You have only %{things} due.",
    too_many_disbands: "You have only %{things} due."
  }.freeze
  GENERIC = "That order isn't legal.".freeze
  UNREADABLE = "That order couldn't be read.".freeze
  NOTHING_TO_ORDER = "You have nothing to order in this phase.".freeze # a Submit from a seat that has nothing to order (spec 046 D7)

  Saved = Data.define(:changed, :submitted)

  def claimed? = account_id.present?

  # One conditional write: the seat must still carry the token it was read with and have no account, so a seat reissued while the
  # request ran is not claimed (spec 044 D2, AC-1.6). Returns :claimed; :already when this account holds it (a double tap); :taken when
  # another account holds it or the token changed; :holds_other when the account holds another seat of this game (the unique index).
  def claim_by(account)
    rows = Seat.where(id: id, token_digest: token_digest, account_id: nil).update_all(account_id: account.id, updated_at: Time.current)
    return :claimed if rows == 1

    current = Seat.find_by(id: id)
    current && current.account_id == account.id && current.token_digest == token_digest ? :already : :taken
  rescue ActiveRecord::RecordNotUnique
    :holds_other
  end

  # The seat of this game the account holds other than this one, or nil (spec 044 D3's fifth state, which names its power).
  def other_seat_of(account) = game.seats.to_a.find { |other| other.account_id == account.id && other.id != id }

  # An unheld seat has no token and no held_since (spec 048 D1, D7); the table's check constraint keeps the two together.
  def held? = held_since.present?

  # This seat's own orders for a phase, { "lon" => order }. With save_orders! and clear_orders!, the only way anything
  # outside Phase reads or writes saved orders (spec 022 FR-9).
  def orders_for(phase) = saved_orders.where(phase_id: phase.id).to_h { |row| [ row.province, row.content ] }

  def submitted?(phase) = submissions.exists?(phase_id: phase.id)

  # When the host entered this seat in the phase, oldest first (spec 026 D6). Times only: no order, no count of orders. A step-in made
  # while the seat was unheld is not the owner's to be told of: only those at or after held_since count (spec 048 D7, AC-4.15).
  def step_in_times(phase)
    times = step_ins.where(phase_id: phase.id).order(:id).pluck(:created_at)
    held_since ? times.reject { |time| time < held_since } : times
  end

  # Whether the seat became held after the given time (spec 048 D7).
  def became_held_after?(time) = held_since.present? && held_since > time

  # How many units this seat has an order for, without reading or parsing the orders. among: limits it to the orders saved for those
  # provinces, so an order for a unit the seat could not be asked about (a dislodged unit with only a disband) is not counted.
  def ordered_count(phase, among: nil)
    rows = saved_orders.where(phase_id: phase.id)
    rows = rows.where(province: among) if among
    rows.count
  end

  # Saves a set of orders and, if asked, marks the seat submitted. entries is { province => the order's JSON text, or a
  # blank to clear that unit's order }; provinces not named keep what they have. All of one call is one transaction,
  # and either every change is stored or none is (spec 022 FR-2, D4, D8).
  def save_orders!(phase, entries, submit: false)
    before = nil
    saved = Phase.transaction do
      begin
        phase.lock!
      rescue ActiveRecord::RecordNotFound
        raise Phase::Gone # a reopening removed the phase under this save (spec 047 D10)
      end
      raise Phase::Revealed unless phase.open?
      raise Stale unless Seat.exists?(id: id, token_digest: token_digest)

      before = submitted?(phase) # inside the lock, before any change (spec 024 D3)
      # A seat with nothing to order is not waited for and never counts as submitted; its duties come from the position alone (spec 046 D7).
      duties = Duties.for(phase.position, power)
      raise Refusal, NOTHING_TO_ORDER if submit && duties.idle?

      parsed = entries.to_h do |province, text|
        unit = subject_at(phase, province.to_s) # every key is checked, a blank value included
        [ province.to_s, clearing?(text) ? nil : read_order(phase, province.to_s, text.to_s, unit) ]
      end
      stored = orders_for(phase)
      enforce_caps!(duties, stored, parsed)
      changed = false
      parsed.each do |province, order|
        if order.nil?
          changed |= saved_orders.where(phase_id: phase.id, province: province).destroy_all.any?
        elsif stored[province] != order
          row = saved_orders.find_or_initialize_by(phase_id: phase.id, province: province)
          row.content = order
          row.save!
          changed = true
        end
      end
      submissions.where(phase_id: phase.id).destroy_all if changed
      submissions.find_or_create_by!(phase_id: phase.id) if submit
      Saved.new(changed: changed, submitted: submitted?(phase))
    end
    phase.game.broadcast_seat_status if saved.submitted != before # only a flip of the submitted state is news (spec 024 D3)
    saved
  end

  # Deletes this seat's saved orders and its submission for the phase (a reissue, spec 022 D9). The caller holds the phase lock.
  # Returns whether a submission was removed, which is what the status stream is told about (spec 024 D3).
  def clear_orders!(phase)
    orders = saved_orders.where(phase_id: phase.id).destroy_all
    withdrawn = submissions.where(phase_id: phase.id).destroy_all
    raise Phase::Revealed unless (orders + withdrawn).all?(&:destroyed?) # a guard refused: the phase was revealed under us

    withdrawn.any?
  end

  # Uniqueness is the database's job: the index on [game_id, power] is the only arbiter of "taken".
  validates :power, inclusion: { in: ->(_seat) { RulesEngine.powers.map { |power| power.id.to_s } } }

  private

  def clearing?(text) = text.to_s.strip.empty?

  # The unit an order for this key is about, or a refusal: a key that is not a province is unreadable. In a retreat phase the key is the
  # province of one of the seat's dislodged units; otherwise it is the province of one of the seat's units. A province where the seat has
  # none gets the same sentence whether it is empty or held by another power. In an adjustment phase the key is a province too, but a
  # build province has no unit of the seat's, so there is none to find and the answer is nil: read_order refuses every order but a build
  # that has no unit, and a blank only clears (spec 046 D5, D13). The message echoes only a key already known to be a province (spec 022
  # FR-2).
  def subject_at(phase, province)
    raise Refusal, UNREADABLE unless province.match?(/\A[a-z]{3}\z/) && RulesEngine.province?(province)

    position = phase.position
    candidates = position.phase == :retreat ? position.dislodged_units.map(&:unit) : position.units
    unit = candidates.find { |candidate| candidate.location.province.to_s == province && candidate.power.to_s == power }
    return unit if unit || position.phase == :adjustment

    raise Refusal, position.phase == :retreat ? "No unit of yours is waiting to retreat from #{province.upcase}." : "You have no unit in #{province.upcase}."
  end

  # A seat never stores more builds than it has builds due, or more disbands than disbands due: the gem would not carry out the extra
  # order, and which one is arbitrary (spec 046 D6). What counts is what would be saved when the call is done: what is stored, with
  # this call's orders put over it and its blanks taken out. The call is one transaction, so a refusal leaves nothing of it saved.
  def enforce_caps!(duties, stored, parsed)
    return unless duties.kind == :adjustment

    projected = stored.merge(parsed.compact).except(*parsed.select { |_, order| order.nil? }.keys)
    types = projected.values.map { |order| order.to_h["type"] }
    raise Refusal, format(REASONS[:too_many_builds], things: counted(duties.builds_due, "build")) if types.count("build") > duties.builds_due
    raise Refusal, format(REASONS[:too_many_disbands], things: counted(duties.disbands_due, "disband")) if types.count("disband") > duties.disbands_due
  end

  def counted(count, word) = count == 1 ? "1 #{word}" : "#{count} #{word}s"

  # The refusals in the order of FR-2: the key and unit (subject_at), then readable, then `at`, then power, then the check. A message is shown
  # only to the sender and echoes only what has been checked: the province key once it is known to be a province, and for a build the unit
  # type the gem accepted ("a fleet in STP"). It never repeats the text that was sent.
  def read_order(phase, province, text, unit)
    order = begin
      RulesEngine.load_order(JSON.parse(text))
    rescue JSON::ParserError, RulesEngine::InvalidInput
      raise Refusal, UNREADABLE
    end
    raise Refusal, UNREADABLE unless order && order.at.to_s == province
    raise Refusal, "That order isn't for your power." unless order.power.to_s == power
    # Only a build has no unit to name; every other order is about a unit, so one that has none is refused here, never dereferenced.
    raise Refusal, "You have no unit in #{province.upcase}." if unit.nil? && order.to_h["type"] != "build"

    check = RulesEngine.check(phase.position, order)
    return order if check.legal

    phrase = noun_phrase(phase, order, unit, province)
    raise Refusal, format(REASONS.fetch(check.reasons.first, GENERIC), unit: phrase, Unit: phrase.upcase_first)
  end

  # The unit an order is about, in words: "the army in LON" for a move, "the dislodged army in VIE" for a retreat and "a fleet in STP" for
  # a build (spec 046 D13).
  def noun_phrase(phase, order, unit, province)
    place = "in #{province.upcase}"
    if order.to_h["type"] == "build"
      type = order.to_h["unit_type"].to_s
      "#{type == 'army' ? 'an' : 'a'} #{type} #{place}"
    elsif phase.position.phase == :retreat
      "the dislodged #{unit.type} #{place}"
    else
      "the #{unit.type} #{place}"
    end
  end
end
