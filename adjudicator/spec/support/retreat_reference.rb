# frozen_string_literal: true

require_relative "board"

# A slow, independent reference for a retreat phase (Story 7 of spec 036). It writes the rule of
# docs/interface.md `## Retreats` again from the map's adjacency and the position, and shares no
# code with the gem's retreat logic.
module RetreatReference
  MAP = TA::Map.classic

  module_function

  # May this order stand? An order is legal when its class belongs to a retreat phase, its power
  # owns a dislodged unit at `at`, and (for a retreat) the destination follows the rule.
  def legal?(position, order)
    return false unless position.phase == :retreat && [O::Retreat, O::Disband].include?(order.class)

    entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
    return false unless entry && entry.unit.power == order.power
    return true if order.is_a?(O::Disband)

    open?(position, entry, order.destination)
  end

  def open?(position, entry, to)
    unit = entry.unit
    from = unit.location
    return false if to.province == from.province
    return false if unit.type == :army && to.coast
    return false if unit.type == :fleet && to.coast.nil? != MAP.coasts(to.province).empty?
    return false unless MAP.adjacent?(unit.type, from, to)
    return false if to.province == entry.attacker_from && !entry.by_convoy
    return false if position.units.any? { |other| other.location.province == to.province }

    !position.standoffs.include?(to.province)
  end

  # The results of the submitted orders, then the implied disbands, and the units that stand
  # afterwards. Returns [[class, at, result, submitted], ...] and a list of unit hashes.
  def run(position, orders)
    legal = orders.select { |order| legal?(position, order) }
    claims = legal.grep(O::Retreat).group_by { |order| order.destination.province }
    placed = claims.values.select { |group| group.size == 1 }.flatten
    rows = orders.map do |order|
      result = if !legal.include?(order) then :void
               elsif order.is_a?(O::Disband) then :disbanded
               elsif placed.include?(order) then :succeeded
               else :bounced
               end
      [order.class, order.at, result, true]
    end
    rows += position.dislodged_units.reject { |entry| legal.any? { |order| order.at == entry.unit.location.province } }
                     .map { |entry| [O::Disband, entry.unit.location.province, :disbanded, false] }
    units = position.units.map(&:to_h) + placed.map do |order|
      entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
      TA::Unit.new(power: order.power, type: entry.unit.type, location: order.destination).to_h
    end
    [rows, units.sort_by { |unit| unit["location"]["province"] }]
  end
end
