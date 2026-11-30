# frozen_string_literal: true

require_relative "random_boards"
require_relative "random_convoy_boards"
require_relative "retreating"

# Seeded retreat-phase positions with random orders, for the agreement and reference specs
# (Stories 4 and 7 of spec 036).
module RetreatBoards
  MAP = TA::Map.classic
  POWERS = MAP.powers.map(&:id).freeze
  SEAS = MAP.provinces.select { |province| province.type == :sea }.map(&:id).freeze
  LAND = MAP.provinces.reject { |province| province.type == :sea }.map(&:id).freeze
  # [province, [[sea, coast], [sea, coast]]]: two seas whose fleets reach different coasts of it.
  CLASHES = [[:bul, [[:bla, :ec], [:aeg, :sc]]],
             [:spa, [[:gas, :nc], [:wes, :sc]]],
             [:stp, [[:bar, :nc], [:bot, :sc]]]].freeze
  PLACES = {}

  module_function

  # [position, orders] pairs, each position holding at least one dislodged unit: `adjudicated` of them
  # made by adjudicating random movement boards, then `built` built directly.
  def boards(adjudicated:, built:, seed:)
    rng = Random.new(seed)
    adjudicated(rng, adjudicated) + Array.new(built) { |index| built(rng, index) }
  end

  def positions(**counts) = boards(**counts).map(&:first)

  # Where a unit can step to in one step, as locations of a legal shape: an army names no coast, and a
  # fleet names the coast of a split-coast province.
  def places(unit)
    PLACES[unit] ||= Board.locations.select do |to|
      next false if unit.type == :army && to.coast
      next false if unit.type == :fleet && to.coast.nil? != MAP.coasts(to.province).empty?

      MAP.adjacent?(unit.type, unit.location, to)
    end
  end

  # Retreat positions made by adjudicating random movement boards. Boards with a paradox, or with no
  # dislodged unit, are skipped.
  def adjudicated(rng, count)
    found = []
    attempts = 0
    while found.size < count && attempts < 4_000
      attempts += 1
      movement, moves = if attempts.odd?
                          RandomBoards.board(rng, RandomBoards::SHAPES.sample(random: rng))
                        else
                          RandomConvoyBoards.board(rng)
                        end
      result = TA.adjudicate(movement, moves)
      next if result.paradox || result.position.dislodged_units.empty?

      found << [result.position, orders_for(rng, result.position)]
    end
    raise "found only #{found.size} adjudicated retreat positions" if found.size < count

    found
  end

  # A retreat position built directly: one to four dislodged units next to each other (or, for every
  # third board, the two fleets of a coast clash), their attackers, a few other units and standoffs.
  def built(rng, index)
    clash = CLASHES.sample(random: rng) if (index % 3).zero?
    fallen = clash ? clash.last.map { |sea, _| make_unit(rng, :fleet, sea.to_s) } : cluster(rng, split: (index % 3) == 1)
    entries = fallen.map do |unit|
      TA::DislodgedUnit.new(unit: unit, attacker_from: places(unit).map(&:province).sample(random: rng),
                            by_convoy: rng.rand < 0.3)
    end
    taken = entries.map { |entry| entry.unit.location.province }
    attackers = entries.map(&:attacker_from).uniq - taken
    extra = (LAND + SEAS - taken - attackers).sample(rng.rand(0..5), random: rng)
    units = (attackers + extra).map { |province| occupant(rng, province) }
    free = LAND + SEAS - taken - units.map { |unit| unit.location.province }
    position = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: units, ownership: {},
                                dislodged_units: entries, standoffs: free.sample(rng.rand(0..2), random: rng))
    [position, clash ? clash_orders(clash, position) : orders_for(rng, position)]
  end

  def make_unit(rng, type, at) = Board.unit(POWERS.sample(random: rng), type, at)

  # One to four units standing in or next to one province, so their retreats can meet.
  def cluster(rng, split: false)
    center = LAND.sample(random: rng)
    near = LAND.select { |province| MAP.adjacent?(:army, L.new(province: center), L.new(province: province)) }
    units = ([center] + near).sample(rng.rand(1..4), random: rng).map { |province| occupant(rng, province) }
    return units unless split

    # Every third built board also drops a fleet on a split coast.
    taken = units.map { |unit| unit.location.province }
    province = (%i[bul spa stp] - taken).sample(random: rng)
    units + [make_unit(rng, :fleet, "#{province}/#{MAP.coasts(province).sample(random: rng)}")]
  end

  # A unit that can stand in the province: an army inland, a fleet at sea, either on a coast.
  def occupant(rng, province)
    type = case MAP.province(province).type
           when :sea then :fleet
           when :inland then :army
           else rng.rand < 0.5 ? :fleet : :army
           end
    coast = MAP.coasts(province).sample(random: rng) if type == :fleet
    make_unit(rng, type, coast ? "#{province}/#{coast}" : province.to_s)
  end

  # Both fleets of a coast clash retreat to their own coast of the one province.
  def clash_orders(clash, position)
    province, pairs = clash
    coasts = pairs.to_h
    position.dislodged_units.map do |entry|
      O::Retreat.new(power: entry.unit.power, at: entry.unit.location.province,
                     destination: L.new(province: province, coast: coasts.fetch(entry.unit.location.province)))
    end
  end

  # One order per dislodged unit, chosen at random: none, a disband, a retreat to a place the unit
  # steps to (legal or not), a retreat to a province another unit retreats to, an order of another
  # power, a movement order; plus a movement order for one unit that wasn't dislodged.
  def orders_for(rng, position)
    chosen = []
    position.dislodged_units.each do |entry|
      unit = entry.unit
      at = unit.location.province
      case rng.rand(9)
      when 0 then next
      when 1 then chosen << O::Disband.new(power: unit.power, at: at)
      when 2, 3, 4 then chosen << O::Retreat.new(power: unit.power, at: at, destination: place_for(rng, unit))
      when 5, 6
        chosen << O::Retreat.new(power: unit.power, at: at, destination: shared_place(rng, unit, chosen) || place_for(rng, unit))
      when 7
        chosen << O::Retreat.new(power: (POWERS - [unit.power]).sample(random: rng), at: at, destination: place_for(rng, unit))
      else chosen << O::Hold.new(power: unit.power, at: at)
      end
    end
    dislodged_at = position.dislodged_units.map { |entry| entry.unit.location.province }
    idle = position.units.reject { |unit| dislodged_at.include?(unit.location.province) }.sample(random: rng)
    chosen << O::Hold.new(power: idle.power, at: idle.location.province) if idle && rng.rand < 0.4
    chosen
  end

  # A place the unit steps to; a province no unit can reach when it has none, so the order is illegal.
  def place_for(rng, unit) = places(unit).sample(random: rng) || L.new(province: :vie)

  # A place in a province that another chosen retreat names, when this unit steps there too.
  def shared_place(rng, unit, chosen)
    chosen.grep(O::Retreat).filter_map do |order|
      places(unit).select { |place| place.province == order.destination.province }.sample(random: rng)
    end.sample(random: rng)
  end
end
