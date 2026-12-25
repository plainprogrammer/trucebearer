# Words for provinces and orders on the order screen and the picker. It reads an order's hash form, so it names
# no gem class.
module OrderLabelHelper
  COASTS = { "nc" => "north coast", "sc" => "south coast", "ec" => "east coast" }.freeze

  # "Liverpool (LVP)", the abbreviation in the mono face.
  def province_label(id)
    id = id.to_s
    safe_join([ RulesEngine.province_name(id), " (", tag.span(id.upcase, class: "mono"), ")" ])
  end

  # "Spain (SPA), south coast", and for no coast the province alone. The one wording of a place a unit stands on, so every line
  # that names a fleet's coast reads as "Check the board" does (docs/behavior/orders.md, "Order pickers").
  def place_words(id, coast = nil)
    return province_label(id) unless coast

    safe_join([ province_label(id), ", ", COASTS.fetch(coast.to_s) ])
  end

  # An order in words with full names. It is given the unit as well, because a move's hash has no unit type. The unit may be nil (a
  # result row for an order whose unit is not on the board): the move then has no convoy remark. convoyed: the seat's own saved
  # orders carry this move by sea (OwnConvoys); only the seat's order list says so.
  # result: a result row's outcome symbol as text, nil elsewhere (docs/behavior/results-and-history.md, "Results").
  # supported_coast: the coast of the fleet a support names (supported_coast below, or the results reader), or nil.
  def order_words(order, unit, convoyed: false, result: nil, supported_coast: nil)
    h = order.to_h
    case h["type"]
    when "hold" then "Hold"
    when "move" then move_words(h, unit, convoyed, result)
    when "move_via_convoy" then safe_join([ "Move to ", province_label(h["to"]), " by convoy" ])
    when "support_hold" then safe_join([ "Support hold in ", place_words(h["target"], supported_coast) ])
    when "support_move" then safe_join([ "Support ", supported_words(h["from"], supported_coast), " to ", province_label(h["to"]) ])
    when "convoy" then safe_join([ "Convoy ", province_label(h["from"]), " to ", province_label(h["to"]) ])
    when "retreat" then retreat_words(h)
    when "disband" then "Disband"
    when "build" then build_words(h)
    end
  end

  # The coast of the fleet a support order names, read from the position the order is given in: a support's hash names the
  # unit by its province alone. nil for every other order, for no order, and for a supported unit on no coast.
  def supported_coast(order, position)
    province = order && PhaseResults.supported_province(order.to_h)
    return unless province

    position.units.find { |unit| unit.location.province.to_s == province }&.location&.coast&.to_s
  end

  # What the order screen says before its list of units, by the kind of phase.
  def order_lead(kind)
    case kind
    when :retreat then "Tap a unit to choose where it retreats, or to disband it. A unit with no order is disbanded."
    when :build then "Tap a home center to choose a build."
    when :disband then "Tap a unit to disband it."
    else "Tap a unit to give it an order. A unit with no order holds."
    end
  end

  # What a row says for no saved order: a unit holds, a dislodged unit is disbanded, a home center has no build, a unit is kept.
  def no_order_words(kind) = { retreat: "disbands", build: "no build", disband: "keeps" }.fetch(kind, "holds")

  # What is made of a disband the seat did not choose, in words of our own (the rule is DATC 6.J).
  def disband_default_words
    "If you don't choose, your unit farthest from your supply centers goes first. At the same distance, a fleet goes before an army."
  end

  # The last line of the reveal confirmation: what happens to what a power did not order.
  def unordered_closing(kind)
    case kind
    when :retreat then "Their dislodged units will be disbanded."
    when :adjustment then "Builds they haven't ordered are not made, and disbands they haven't ordered are made for them."
    else "Their unordered units will hold."
    end
  end

  private

  # The place a support of a move names, with the coast of a fleet on one; the comma closes the coast before "to".
  def supported_words(id, coast)
    return province_label(id) unless coast

    safe_join([ place_words(id, coast), "," ])
  end

  # "Build an army", "Build a fleet, south coast".
  def build_words(h)
    type = h["unit_type"]
    parts = [ "Build #{type == 'army' ? 'an' : 'a'} #{type}" ]
    parts << ", #{COASTS.fetch(h['coast'])}" if h["coast"]
    safe_join(parts)
  end

  def retreat_words(h)
    destination = h["destination"]
    parts = [ "Retreat to ", province_label(destination["province"]) ]
    parts << ", #{COASTS.fetch(destination["coast"])}" if destination["coast"]
    safe_join(parts)
  end

  def move_words(h, unit, convoyed, result)
    destination = h["destination"]
    parts = [ "Move to ", province_label(destination["province"]) ]
    parts << ", #{COASTS.fetch(destination["coast"])}" if destination["coast"]
    parts << convoy_words(convoyed, result) if unit&.type == :army && !RulesEngine.army_adjacent?(h["at"], destination["province"])
    safe_join(parts)
  end

  # What follows a move only a convoy can make. A result row says how the army was to go, whatever became of it; a void
  # order went no way at all, so it keeps the words of an order not yet carried.
  def convoy_words(convoyed, result)
    return " by convoy" if %w[succeeded bounced no_route].include?(result)

    convoyed ? ", convoy ordered" : ", needs a convoy"
  end
end
