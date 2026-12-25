# The words of our own for what became of an order. Keyed by the gem's documented result symbols as text (the hash form),
# and "dislodged" for the flag. Read with fetch, so a symbol the table lacks fails loudly in the suite, never silently on a phone.
module OutcomeHelper
  OUTCOME_WORDS = {
    "succeeded" => "Succeeded", "bounced" => "Bounced", "no_route" => "No route", "held" => "Held", "given" => "Given",
    "cut" => "Support cut", "unmatched" => "Not used", "disrupted" => "Convoy disrupted", "void" => "Not a legal order",
    "disbanded" => "Disbanded", "ignored" => "Not carried out", "dislodged" => "Dislodged"
  }.freeze

  # Only these four have a glyph; the others stay words alone.
  OUTCOME_GLYPHS = { "succeeded" => :succeeded, "bounced" => :bounced, "cut" => :cut, "dislodged" => :dislodged }.freeze

  def outcome_words(kind) = OUTCOME_WORDS.fetch(kind.to_s)

  # The glyph that goes before the word of this kind, or nil. It depends on the kind alone, as the word does.
  def outcome_glyph(kind) = OUTCOME_GLYPHS[kind.to_s]

  # The muted line under a row that says what the app knows of how it came about, or nil: an order the app supplied
  # because the player's was missing or void (a hold in a movement phase, a disband in a retreat or an adjustment phase), or a
  # retreat that bounced.
  # stranded: the row's unit had nowhere to retreat, so no order was asked of its player.
  def result_note(row, stranded: false)
    type = row.order["type"]
    if type == "retreat" && row.result == "bounced" then "Bounced, so it was disbanded"
    elsif row.submitted then nil
    elsif type == "disband" then removal_note(row, stranded)
    else hold_note(row)
    end
  end

  # The type of unit a row draws the icon of: the unit that stood there, or for a build the type that was ordered (it has no unit yet).
  def result_icon_type(row) = row.order["type"] == "build" ? row.order["unit_type"] : row.unit&.type

  # What a row's heading says before the province: "Build in", "Army in", or "Order for" when its unit is not on the board.
  def result_heading(row)
    return "Build in " if row.order["type"] == "build"

    row.unit ? "#{row.unit.type.to_s.capitalize} in " : "Order for "
  end

  # The province a row's heading ends with: with the coast its unit stood on. A build's heading names the province built in, so
  # it has none, even when a unit of the power stands there.
  def result_place(row) = place_words(row.province, (row.unit&.coast unless row.order["type"] == "build"))

  # The tags a row shows, in order: Dislodged first, then its result, except that "Held" beside "Dislodged" reads as a contradiction.
  def outcome_tags(row)
    return [ row.result ] unless row.dislodged

    [ "dislodged", *(row.result == "held" ? [] : [ row.result ]) ]
  end

  private

  # A disband nobody handed in. Having nowhere to go is said first: then no order could have saved the unit.
  def removal_note(row, stranded)
    return "Removed (nowhere to retreat)" if stranded

    row.voided ? "Removed (not a legal order)" : "Removed (no order given)"
  end

  # The hold a unit was given by default. "Not a legal order" is the tag's own wording, shown by the void order's row.
  def hold_note(row)
    return row.dislodged ? "Not a legal order" : "Not a legal order, so it held" if row.voided

    row.dislodged ? "No order given" : "No order, so it held"
  end
end
