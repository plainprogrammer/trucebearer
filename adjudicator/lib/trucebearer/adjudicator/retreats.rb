# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: the retreat rule (docs/interface.md `## Retreats`, spec 036). One place decides
    # whether a dislodged unit may go to a location: `destination_reason`. The options, the
    # check of a Retreat order and the list of legal orders all use it, so they can't disagree.
    module Retreats
      ORDERS = [Order::Retreat, Order::Disband].freeze

      module_function

      def order?(order) = ORDERS.any? { |klass| order.is_a?(klass) }

      # The first failing condition's reason for a Retreat or Disband, or nil when it is legal.
      def reason(position, order)
        return :wrong_phase unless position.phase == :retreat

        entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
        return :no_such_unit unless entry
        return :foreign_unit unless entry.unit.power == order.power
        return nil if order.is_a?(Order::Disband)

        destination_reason(position, entry, order.destination)
      end

      # TA.retreat_options: the locations a dislodged unit may retreat to, sorted.
      def options(position, unit)
        Shape.instance_of!(position, Position, "position")
        Shape.instance_of!(unit, Unit, "unit")
        entry = dislodged_entry(position, unit)
        return [] unless entry

        candidates(unit).select { |destination| destination_reason(position, entry, destination).nil? }
      end

      # The legal orders of a dislodged unit: the disband the unit follows when nobody orders it,
      # then one retreat for each option.
      def legal_orders(position, unit)
        return [] unless dislodged_entry(position, unit)

        at = unit.location.province
        [Order::Disband.new(power: unit.power, at: at)] +
          options(position, unit).map { |destination| Order::Retreat.new(power: unit.power, at: at, destination: destination) }
      end

      # The rule of docs/interface.md, tried in its order. Returns the reason a unit may not go
      # to the destination, or nil when it may.
      def destination_reason(position, entry, destination)
        unit = entry.unit
        province = destination.province
        return :own_province if province == unit.location.province

        coasts = Reach.step_coasts(unit, province)
        return :not_reachable if coasts.empty?

        coast = Check.coast_reason(unit, destination, coasts)
        return coast if coast
        return :attacker_province if province == entry.attacker_from && !entry.by_convoy
        return :occupied if position.units.any? { |other| other.location.province == province }

        :standoff if position.standoffs.include?(province)
      end

      # The dislodged-unit entry that holds this exact unit, in a retreat-phase position.
      def dislodged_entry(position, unit)
        return nil unless position.phase == :retreat

        position.dislodged_units.find { |entry| entry.unit == unit }
      end

      # Where a unit could go in one step, as locations sorted by province and then coast.
      def candidates(unit)
        location = unit.location
        places =
          if unit.type == :army
            Reach::ARMY_STEPS.fetch(location.province).map { |province| [province, nil] }
          else
            Reach::FLEET_STEPS.fetch([location.province, location.coast])
          end
        places.sort_by { |province, coast| [province.to_s, coast.to_s] }
              .map { |province, coast| Location.new(province: province, coast: coast) }
      end
    end
    private_constant :Retreats
  end
end
