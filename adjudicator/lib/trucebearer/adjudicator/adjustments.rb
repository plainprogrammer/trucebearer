# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: the adjustment rule (docs/interface.md `## Adjustments`, spec 037). Counts, the
    # capture of centers after a fall, the reasons a build or a disband may not stand, and the
    # legal builds and disbands. `reason` is the one place a build or disband is judged, so
    # checking and the legal lists can't disagree.
    module Adjustments
      MAP = Map.classic

      module_function

      # TA.adjustment_counts: one AdjustmentCount for each power, sorted by power.
      def counts(position)
        Shape.instance_of!(position, Position, "position")
        MAP.powers.map { |power| count_for(position, power.id) }
      end

      # TA.capture_centers: in a fall, each center holding a unit goes to that unit's power
      # (docs/interface.md `## Adjustments`). A spring position comes back as it is.
      def capture_centers(position)
        Shape.instance_of!(position, Position, "position")
        return position unless position.season == :fall

        taken = position.units.to_h { |unit| [unit.location.province, unit.power] }.slice(*Shape::SUPPLY_CENTERS)
        Position.new(map: position.map, season: position.season, year: position.year, phase: position.phase,
                     units: position.units, ownership: position.ownership.merge(taken),
                     dislodged_units: position.dislodged_units, standoffs: position.standoffs)
      end

      # One power's count. `reason` calls this for every order, so it works out one power only.
      def count_for(position, power)
        centers = position.ownership.count { |_, owner| owner == power }
        units = position.units.count { |unit| unit.power == power }
        AdjustmentCount.new(power: power, centers: centers, units: units,
                            builds: [centers - units, 0].max, disbands: [units - centers, 0].max)
      end
    end
    private_constant :Adjustments
  end
end
