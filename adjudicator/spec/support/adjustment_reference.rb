# frozen_string_literal: true

require_relative "board"

# A slow, independent reference for an adjustment phase (Story 8 of spec 037). It writes the rules of
# docs/interface.md `## Adjustments` again from the map and the position, and it works the civil-disorder
# distances out by Floyd-Warshall over every pair of provinces, where the gem searches from the centers.
module AdjustmentReference
  MAP = TA::Map.classic
  IDS = MAP.provinces.map(&:id).freeze
  INFINITE = 10_000

  module_function

  # distance[a][b] over the province graph: a and b touch when some army step or fleet step joins them.
  def distance_table
    @distance_table ||= begin
      table = IDS.to_h { |a| [a, IDS.to_h { |b| [b, a == b ? 0 : INFINITE] }] }
      places = Board.locations
      IDS.each do |a|
        IDS.each do |b|
          next if a == b

          touch = places.select { |p| p.province == a }.product(places.select { |p| p.province == b }).any? do |from, to|
            %i[army fleet].any? do |type|
              next false if type == :army && (from.coast || to.coast)
              next false if type == :fleet && (from.coast.nil? != MAP.coasts(a).empty? || to.coast.nil? != MAP.coasts(b).empty?)

              MAP.adjacent?(type, from, to)
            end
          end
          table[a][b] = 1 if touch
        end
      end
      IDS.each { |k| IDS.each { |i| IDS.each { |j| table[i][j] = [table[i][j], table[i][k] + table[k][j]].min } } }
      table
    end
  end

  def count(position, power)
    centers = position.ownership.count { |_, owner| owner == power }
    units = position.units.count { |unit| unit.power == power }
    [[centers - units, 0].max, [units - centers, 0].max]
  end

  # May this order stand on its own?
  def legal?(position, order)
    return false unless position.phase == :adjustment

    builds, disbands = count(position, order.power)
    case order
    when O::Build
      province = MAP.province(order.at)
      builds.positive? && province.home == order.power && position.ownership[order.at] == order.power &&
        position.units.none? { |unit| unit.location.province == order.at } &&
        !(order.unit_type == :fleet && province.type == :inland) &&
        !(order.unit_type == :army && order.coast) &&
        !(order.unit_type == :fleet && !province.coasts.empty? && order.coast.nil?)
    when O::Disband
      unit = position.units.find { |candidate| candidate.location.province == order.at }
      !unit.nil? && unit.power == order.power && disbands.positive?
    else false
    end
  end

  # Returns [rows, units]: rows are [class, at, result, submitted], and units the hash forms of the units
  # standing afterwards, sorted by province.
  def run(position, orders)
    allowance = Board.powers.to_h { |power| [power, count(position, power)] }
    built = {}
    gone = {}
    rows = orders.map do |order|
      result =
        if !legal?(position, order) then :void
        elsif order.is_a?(O::Build)
          if allowance[order.power][0].positive? && !built.key?(order.at)
            allowance[order.power][0] -= 1
            built[order.at] = order
            :succeeded
          else :ignored end
        elsif allowance[order.power][1].positive? && !gone.key?(order.at)
          allowance[order.power][1] -= 1
          gone[order.at] = true
          :disbanded
        else :ignored
        end
      [order.class, order.at, result, true]
    end
    implied = Board.powers.flat_map { |power| civil_disorder(position, power, allowance[power][1], gone) }
    rows += implied.sort_by { |unit| unit.location.province }.map { |unit| [O::Disband, unit.location.province, :disbanded, false] }
    kept = position.units.reject { |unit| gone.key?(unit.location.province) || implied.include?(unit) }.map(&:to_h)
    made = built.values.map do |order|
      { "power" => order.power.to_s, "type" => order.unit_type.to_s,
        "location" => { "province" => order.at.to_s, "coast" => order.coast&.to_s } }
    end
    [rows, (kept + made).sort_by { |unit| unit["location"]["province"] }]
  end

  def civil_disorder(position, power, owed, gone)
    return [] unless owed.positive?

    centers = position.ownership.select { |_, owner| owner == power }.keys
    far = ->(unit) { centers.map { |center| distance_table[unit.location.province][center] }.min || INFINITE }
    position.units.select { |unit| unit.power == power && !gone.key?(unit.location.province) }
            .sort_by { |unit| [-far.(unit), unit.type == :fleet ? 0 : 1, MAP.province(unit.location.province).name] }.first(owed)
  end
end
