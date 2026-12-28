require_relative "rules_helpers"

# Builds the stored result of a revealed phase from hash forms, for the results specs. One builder sets both the outcomes' dislodged
# flags and the position's dislodged units, so a banner count and a tag count can be compared.
module ResultsFixtures
  include RulesHelpers

  # outcomes: [[order_hash, result, submitted, dislodged], ...]; dislodged: [[power, type, province, coast or none], ...] for the position after the phase.
  # It obeys the gem's "Impossible objects" rules: a result that suits its order class, no dislodged void order, submitted outcomes before
  # implied holds, implied holds sorted by province. Returns the phase, revealed, with the next phase opened. The outcomes are written by hand
  # for some powers only, so each power gets a seat that submits before the reveal (seated: true, the default) and none is absent in the
  # results; an example that wants an absent power passes seated: false.
  def revealed_phase_with(game, outcomes:, dislodged: [], paradox: false, units: nil, seated: true)
    phase = game.current_phase
    phase.update_columns(position: rules_position(units: units)) if units
    phase.reload
    submit_every_seat!(game, phase) if seated
    after = phase.position.to_h.merge(
      "phase" => "retreat",
      "dislodged_units" => dislodged.map do |power, type, province, coast|
        { "unit" => unit_hash(power, type, province, coast), "attacker_from" => "bul", "by_convoy" => false }
      end
    )
    hash = { "format" => 1, "paradox" => paradox, "position" => after,
             "outcomes" => outcomes.map { |order, result, submitted, flag| { "order" => order, "result" => result.to_s, "submitted" => submitted, "dislodged" => flag } } }
    # One update_columns call sets both columns the check constraint ties together; the column's own type serialises the loaded result.
    phase.update_columns(adjudication: RulesEngine.load_adjudication(hash), revealed_at: Time.current)
    game.phases.create!(number: phase.number + 1, position: phase.position)
    phase.reload
  end

  def submit_every_seat!(game, phase)
    RulesEngine.powers.each do |power|
      seat = game.seats.find_by(power: power.id.to_s) || game.take_seat!(power.id.to_s).first
      seat.save_orders!(phase, {}, submit: true) unless Duties.for(phase.position, seat.power).idle? # nothing to order, nothing to submit
    end
  end

  # Stores a result the real engine made, for a phase of any kind: the open phase is revealed with it and the next opens.
  # position: is the position that was adjudicated (a retreat or adjustment position), which a results page reads the units of.
  def revealed_phase_with_result(game, adjudication, position: nil)
    phase = game.current_phase
    upcoming = phase.position
    phase.update_columns(adjudication: adjudication, revealed_at: Time.current, **(position ? { position: position } : {}))
    game.phases.create!(number: phase.number + 1, position: upcoming)
    phase.reload
  end

  # Reveals a phase from a position and orders, the way the host would: the open phase's position is set from
  # units ([[power, type, province], ...]), each power's orders are saved through its seat (the seat is taken when the game has
  # none), and Phase#reveal! adjudicates them. orders: [[type, power, at, {extra fields}], ...]. Returns the revealed phase.
  # season:, year:, ownership:, phase: and dislodged: set the rest of the position, so a fall, a retreat position or an
  # adjustment position can be revealed; the defaults are the movement phase of spring 1901 with no ownership, as before.
  def reveal_position!(game, units:, orders:, **position)
    phase = game.open_phase
    phase.update_columns(position: rules_position(units: units, **position))
    phase.reload
    orders.map { |type, power, at, rest| rules_order(type, power, at, **(rest || {})) }
          .group_by { |order| order.to_h["power"] }.each do |power, list|
      seat = game.seats.find_by(power: power) || game.take_seat!(power).first
      seat.save_orders!(phase, list.to_h { |order| [ order.to_h["at"], json_of(order) ] }, submit: true)
    end
    phase.reveal!
    phase.reload
  end
end
