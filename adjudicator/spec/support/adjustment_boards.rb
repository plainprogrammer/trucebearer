# frozen_string_literal: true

require_relative "board"
require_relative "adjusting"
require_relative "adjustment_reference"

# Seeded adjustment-phase positions with random orders, for the agreement and reference specs
# (Stories 5 and 8 of spec 037).
module AdjustmentBoards
  MAP = TA::Map.classic
  POWERS = MAP.powers.map(&:id).freeze
  CENTERS = MAP.supply_centers.freeze
  LAND = MAP.provinces.reject { |province| province.type == :sea }.map(&:id).freeze
  FLEETS = Board.fleet_locations.freeze

  module_function

  # `count` pairs of [position, orders]. A home center belongs to its power three times in four, any other
  # center to a random power (a third of them to nobody). Each power gets between 0 and 3 units more or
  # fewer than its centers, on random free places, a fleet naming a coast where needed. Every tenth board
  # takes every center from one power and gives it one to three units.
  def boards(count:, seed:)
    rng = Random.new(seed)
    Array.new(count) { |index| board(rng, index) }
  end

  def positions(**counts) = boards(**counts).map(&:first)

  def board(rng, index)
    ownership = {}
    CENTERS.each do |center|
      home = MAP.province(center).home
      if home && rng.rand(4) < 3 then ownership[center] = home
      elsif rng.rand(3).positive? then ownership[center] = POWERS.sample(random: rng)
      end
    end
    ownership.delete_if { |_, power| power == POWERS.last } if (index % 10).zero?
    taken = {}
    units = POWERS.flat_map do |power|
      wanted = [ownership.values.count(power) + rng.rand(-3..3), 0].max
      wanted = rng.rand(1..3) if (index % 10).zero? && power == POWERS.last
      Array.new(wanted) { unit_for(rng, power, taken) }.compact
    end
    season = index.even? ? :fall : :spring
    position = TA::Position.new(map: "classic", season: season, year: 1901 + index, phase: :adjustment, units: units,
                                ownership: ownership, dislodged_units: [], standoffs: [])
    [position, orders_for(rng, position)]
  end

  def unit_for(rng, power, taken)
    if rng.rand(3).zero? && (place = FLEETS.reject { |at| taken.key?(at.province) }.sample(random: rng))
      taken[place.province] = true
      return TA::Unit.new(power: power, type: :fleet, location: place)
    end
    province = LAND.reject { |id| taken.key?(id) }.sample(random: rng)
    return nil unless province

    taken[province] = true
    TA::Unit.new(power: power, type: :army, location: TA::Location.new(province: province))
  end

  # Random orders of every kind: builds in home centers (owned or not, occupied or not) and in other
  # provinces, with and without a coast, disbands of real and missing units, of the wrong power, doubled,
  # and movement or retreat orders.
  def orders_for(rng, position)
    homes = CENTERS.select { |center| MAP.province(center).home }
    orders = Array.new(rng.rand(0..9)) do
      case rng.rand(8)
      when 0..2 then targeted_build(rng, position) || build(rng, rng.rand(3).zero? ? CENTERS.sample(random: rng) : homes.sample(random: rng))
      when 3..5 then disband(rng, position)
      when 6 then O::Hold.new(power: POWERS.sample(random: rng), at: LAND.sample(random: rng))
      else O::Retreat.new(power: POWERS.sample(random: rng), at: LAND.sample(random: rng),
                          destination: TA::Location.new(province: LAND.sample(random: rng)))
      end
    end
    orders += orders.sample(rng.rand(0..2), random: rng) # duplicates
    orders.shuffle(random: rng)
  end

  # Half the time: a build by a power that has builds due, in one of its own home centers.
  def targeted_build(rng, position)
    return nil if rng.rand(2).zero?

    owed = POWERS.select { |power| AdjustmentReference.count(position, power)[0].positive? }
    power = owed.sample(random: rng)
    return nil unless power

    center = MAP.home_centers(power).sample(random: rng)
    info = MAP.province(center)
    type = info.type == :inland || rng.rand(2).zero? ? :army : :fleet
    coast = type == :fleet && !info.coasts.empty? ? info.coasts.sample(random: rng) : nil
    O::Build.new(power: power, at: center, unit_type: type, coast: coast)
  end

  def build(rng, province)
    info = MAP.province(province)
    power = rng.rand(5).zero? ? POWERS.sample(random: rng) : (info.home || POWERS.sample(random: rng))
    type = rng.rand(2).zero? ? :army : :fleet
    coast = info.coasts.empty? ? nil : (rng.rand(5).zero? ? nil : info.coasts.sample(random: rng))
    O::Build.new(power: power, at: province, unit_type: type, coast: coast)
  end

  def disband(rng, position)
    unit = position.units.sample(random: rng)
    return O::Disband.new(power: POWERS.sample(random: rng), at: LAND.sample(random: rng)) if unit.nil? || rng.rand(6).zero?

    O::Disband.new(power: rng.rand(8).zero? ? POWERS.sample(random: rng) : unit.power, at: unit.location.province)
  end
end
