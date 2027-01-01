# The words a closed section shows after its name (docs/design-system.md, "Closed section"). Each counts only what is drawn inside.
module FoldHelper
  include OutcomeHelper

  # The viewer's own power first, then the others in the order given. Unchanged for no power, or one with no group.
  def own_group_first(groups, power) = groups.each_with_index.sort_by { |group, index| [ group.power == power ? 0 : 1, index ] }.map(&:first)

  # One power's summary: each tag word with its count, then what changed and who entered the orders.
  def power_summary(group, note)
    changed = group.rows.count(&:changed)
    [ *tag_counts(group.rows), ("#{changed} changed" if changed.positive?), (entered_words if note&.kind == :host) ].compact.join(", ")
  end

  # The summary of every other power in one section. absence may be nil, for results drawn with no notes.
  def other_powers_summary(groups, absence)
    rows = groups.flat_map(&:rows)
    dislodged = rows.count(&:dislodged)
    [ pluralize(groups.size, "power"), pluralize(rows.size, "order"), ("#{dislodged} dislodged" if dislodged.positive?),
      (entered_words if groups.any? { |group| absence&.note_for(group.power)&.kind == :host }) ].compact.join(", ")
  end

  def phases_summary(count) = pluralize(count, "phase")

  # seats: power id to Seat. A power with no seat, or a seat no player has, is not held.
  def seats_summary(seats)
    held = RulesEngine.powers.count { |power| seats[power.id.to_s]&.held? }
    not_held = RulesEngine.powers.size - held
    [ "#{held} held", ("#{not_held} not held" if not_held.positive?) ].compact.join(", ")
  end

  def game_change_summary(edit:, draw:, reopen:, retire:)
    { "edit the board" => edit, "draw" => draw, "reopen" => reopen, "retire" => retire }.select { |_, offered| offered }.keys.join(", ")
  end

  private

  def entered_words = "entered by the host"

  # Dislodged first, then the order of the table of words. A row with two tags counts under both.
  def tag_counts(rows)
    return [ "no orders" ] if rows.empty?

    order = [ "dislodged", *OutcomeHelper::OUTCOME_WORDS.keys ]
    rows.flat_map { |row| outcome_tags(row).map { |kind| [ order.index(kind), summary_words(kind, row) ] } }
        .tally.sort.map { |(_, words), count| "#{count} #{words}" }
  end

  # "Given" says nothing away from its order, so a summary names what was given. The row's tag stays "Given".
  def summary_words(kind, row)
    return outcome_words(kind).downcase unless kind == "given"

    row.order["type"] == "convoy" ? "convoy given" : "support given"
  end
end
