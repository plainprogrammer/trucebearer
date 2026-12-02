# frozen_string_literal: true

require_relative "board"

# A slow, independent reference for the step between phases. It writes the rule of docs/interface.md ("The next phase") again
# from the position and the map data. It doesn't call TA.next_phase, TA.capture_centers, TA.adjustment_counts,
# TA.legal_builds or Map#victory_centers: it counts centers from `ownership` and units from `units`, finds a free
# home center from the map, and takes the threshold as half of the supply centers, plus one.
module NextPhaseReference
  MAP = TA::Map.classic
  THRESHOLD = MAP.supply_centers.size / 2 + 1

  module_function

  # {position: <hash form>, winner:, skipped:} for a retreat or adjustment position.
  def step(position)
    hash = position.to_h
    case position.phase
    when :adjustment
      done(hash, "spring", position.year + 1, "movement", hash["ownership"], nil, nil)
    when :retreat
      return { position: hash, winner: nil, skipped: nil } unless position.dislodged_units.empty?
      return done(hash, "fall", position.year, "movement", hash["ownership"], nil, nil) if position.season == :spring

      fall(position, hash)
    end
  end

  def fall(position, hash)
    owner = position.ownership.dup
    position.units.each { |unit| owner[unit.location.province] = unit.power if MAP.supply_centers.include?(unit.location.province) }
    ownership = owner.sort.to_h { |center, power| [center.to_s, power.to_s] }
    leader, count = owner.values.tally.max_by { |_, n| n }
    return done(hash, "fall", position.year, "retreat", ownership, leader, nil) if count && count >= THRESHOLD

    if due?(position, owner)
      done(hash, "fall", position.year, "adjustment", ownership, nil, nil)
    else
      done(hash, "spring", position.year + 1, "movement", ownership, nil, :adjustment)
    end
  end

  # Some power must disband, or is owed a build and owns a home center that no unit stands in.
  def due?(position, owner)
    Board.powers.any? do |power|
      centers = owner.values.count(power)
      units = position.units.count { |unit| unit.power == power }
      centers < units ||
        (centers > units && MAP.home_centers(power).any? { |home| owner[home] == power && position.units.none? { |unit| unit.location.province == home } })
    end
  end

  def done(hash, season, year, phase, ownership, winner, skipped)
    { position: hash.merge("season" => season, "year" => year, "phase" => phase, "ownership" => ownership,
                           "dislodged_units" => [], "standoffs" => []),
      winner: winner, skipped: skipped }
  end
end
