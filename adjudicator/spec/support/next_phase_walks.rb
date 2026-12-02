# frozen_string_literal: true

require_relative "board"
require_relative "random_boards"
require_relative "retreat_boards"
require_relative "adjustment_boards"

# Seeded whole-year walks for the step between phases (docs/testing.md, "Independent references"). A walk starts in the spring of 1901 and goes through the phases with
# orders, calling TA.adjudicate and then TA.next_phase after each, until a winner is found or the spring of 1903 begins.
# The starts are biased so that the sample reaches every kind of step: two boards in six hold a power at 17 or 18
# centers with an army on each (so a near miss and a winner), one in six crowds every home center (builds owed and
# nowhere to put them), one in six is built around a fight (so that units are dislodged and a retreat phase is
# pending), and the rest are plain random boards of at most 12 units (cheap to adjudicate).
module NextPhaseWalks
  MAP = TA::Map.classic
  POWERS = MAP.powers.map(&:id).freeze
  CENTERS = MAP.supply_centers.freeze
  NEUTRAL = CENTERS.select { |center| MAP.province(center).home.nil? }.freeze
  FIGHTS = %i[head_to_head supporter_attacked beleaguered circle].freeze

  module_function

  # `count` walks, each an array of [given, step, from]: the position passed to TA.next_phase, its answer, and the
  # phase of the position that was adjudicated to make `given`.
  def walks(count:, seed:)
    rng = Random.new(seed)
    Array.new(count) { |index| walk(rng, index) }
  end

  def walk(rng, index)
    position, kind, first = start(rng, index)
    triples = []
    40.times do
      orders = first || orders_for(rng, position, kind)
      first = nil
      from = position.phase
      given = TA.adjudicate(position, orders).position
      step = TA.next_phase(given)
      triples << [given, step, from]
      break if step.winner

      position = step.position
      break if position.phase == :movement && position.year >= 1903
    end
    triples
  end

  # Boards of kind :hold give no orders (every unit holds); the others get random legal orders.
  def orders_for(rng, position, kind)
    case position.phase
    when :movement then kind == :hold ? [] : RandomBoards.chosen_orders(rng, position, position.units)
    when :retreat then RetreatBoards.orders_for(rng, position)
    else AdjustmentBoards.orders_for(rng, position)
    end
  end

  # [position, kind, first orders or nil]
  def start(rng, index)
    case index % 6
    when 1, 4 then near_win(rng, index)
    when 2 then crowded(rng)
    when 5 then fight(rng)
    else plain(rng, index)
    end
  end

  def army(power, province) = TA::Unit.new(power: power, type: :army, location: TA::Location.new(province: province))

  def spring(units, ownership)
    TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, units: units, ownership: ownership,
                     dislodged_units: [], standoffs: [])
  end

  # One power holds 17 or 18 centers with an army on each; the others hold a few home centers with armies on them. All hold.
  def near_win(rng, index)
    power = POWERS.sample(random: rng)
    centers = (MAP.home_centers(power) + (CENTERS - MAP.home_centers(power)).shuffle(random: rng)).first(index.odd? ? 17 : 18)
    ownership = centers.to_h { |center| [center, power] }
    units = centers.map { |center| army(power, center) }
    units, ownership = win_in_the_fall(rng, power, centers, units, ownership) if index % 12 == 7
    (POWERS - [power]).each do |other|
      (MAP.home_centers(other) - centers).sample(rng.rand(0..2), random: rng).each do |home|
        ownership[home] = other
        units << army(other, home)
      end
    end
    [spring(units, ownership), :hold, nil]
  end

  # The 17-center board of index 7 mod 12: its power also has an army on an unowned neutral center (taken at the end of the
  # fall, which makes 18) and one army more than it has centers (a disband due, in a game that is over).
  def win_in_the_fall(rng, power, centers, units, ownership)
    free = (NEUTRAL - centers).sample(random: rng)
    spare = (MAP.provinces.reject { |province| province.type == :sea || province.supply_center }.map(&:id)).sample(random: rng)
    [units + [army(power, free), army(power, spare)], ownership]
  end

  # Every power owns its home centers with an army on each, and a neutral center besides (most of the time). All hold.
  def crowded(rng)
    ownership = {}
    units = []
    neutral = NEUTRAL.shuffle(random: rng)
    POWERS.each do |power|
      MAP.home_centers(power).each do |home|
        ownership[home] = power
        units << army(power, home)
      end
      ownership[neutral.pop] = power if rng.rand < 0.7
    end
    [spring(units, ownership), :hold, nil]
  end

  # A board built around a fight, so that units are dislodged; its own first orders.
  def fight(rng)
    board, orders = RandomBoards.board(rng, FIGHTS.sample(random: rng))
    ownership = CENTERS.select { rng.rand < 0.5 }.to_h { |center| [center, POWERS.sample(random: rng)] }
    [spring(board.units, ownership), :random, orders]
  end

  def plain(rng, index)
    base = AdjustmentBoards.board(rng, index).first
    [spring(base.units.sample([base.units.size, 12].min, random: rng), base.ownership), :random, nil]
  end

  # Hand-made odd positions: every phase and season in turn, any units and ownership, and, in a retreat or
  # adjustment position, sometimes a stale dislodged unit and sometimes standoffs.
  def odd_positions(count:, seed:)
    rng = Random.new(seed)
    all = MAP.provinces.map(&:id)
    Array.new(count) do |index|
      base = AdjustmentBoards.board(rng, index).first
      phase = %i[movement retreat adjustment][index % 3]
      stale = phase != :movement && (index / 6).even?
      dislodged = stale ? [stale_unit(rng, base)].compact : []
      standoffs = phase != :movement && (stale || index % 5 < 2) ? (all - base.units.map { |unit| unit.location.province }).sample(rng.rand(1..2), random: rng) : []
      TA::Position.new(map: "classic", season: %i[spring fall][(index / 3) % 2], year: 1901 + index, phase: phase,
                       units: base.units, ownership: base.ownership, dislodged_units: dislodged, standoffs: standoffs)
    end
  end

  # A unit of the position as a dislodged unit, its attacker coming from a province next to it (a dislodged unit may
  # share its province with the unit on the board); nil when the position has no unit.
  def stale_unit(rng, position)
    unit = position.units.sample(random: rng)
    return nil unless unit

    from = MAP.provinces.map(&:id).find do |id|
      MAP.adjacent?(unit.type, unit.location, TA::Location.new(province: id, coast: unit.type == :fleet ? MAP.coasts(id).first : nil))
    end
    from && TA::DislodgedUnit.new(unit: unit, attacker_from: from, by_convoy: false)
  end

  # How many steps are of each kind, for the quota of each kind. `from` tells a retreat phase that was never needed (the
  # movement result held no dislodged unit) from one that was played.
  def kinds(triples)
    tally = Hash.new(0)
    triples.each do |given, step, from|
      tally[:retreat_pending] += 1 if step.position.phase == :retreat && !step.winner
      tally[:retreat_unneeded] += 1 if from == :movement && given.dislodged_units.empty?
      tally[:adjustment_played] += 1 if step.position.phase == :adjustment
      tally[:winner] += 1 if step.winner
      next unless given.season == :fall && given.phase == :retreat && given.dislodged_units.empty?

      tally[:seventeen_after_capture] += 1 if step.position.ownership.values.tally.values.max.to_i == 17 && !step.winner
      next unless step.skipped == :adjustment

      owed = POWERS.any? { |power| step.position.ownership.values.count(power) > step.position.units.count { |unit| unit.power == power } }
      tally[owed ? :skipped_no_free_home : :skipped_nothing_due] += 1
    end
    tally
  end
end
