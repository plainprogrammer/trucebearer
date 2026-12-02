# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: resolves a retreat phase (docs/interface.md `## Retreats`). Called by
    # Adjudicate once the input is checked. A legal Retreat succeeds unless another legal Retreat
    # names the same destination province, in which case all of them bounce and their units are
    # disbanded; a dislodged unit with no legal order is disbanded by an implied Disband.
    #
    # @private
    module AdjudicateRetreat
      module_function

      def build(position, orders)
        reasons = orders.map { |order| Check.reason_for(position, order) }
        legal = orders.zip(reasons).filter_map { |order, reason| order unless reason }
        contested = legal.grep(Order::Retreat).group_by { |order| order.destination.province }
                         .values.select { |group| group.size > 1 }.flatten
        followed = legal.to_h { |order| [order.at, order] }

        outcomes = submitted_outcomes(orders, reasons, contested) + implied_outcomes(position, followed)
        Adjudication.new(outcomes: outcomes, paradox: false,
                         position: next_position(position, legal.grep(Order::Retreat) - contested))
      end

      def submitted_outcomes(orders, reasons, contested)
        orders.zip(reasons).map do |order, reason|
          Outcome.new(order: order, result: result_of(order, reason, contested), submitted: true, dislodged: false)
        end
      end

      def result_of(order, reason, contested)
        return :void if reason
        return :disbanded if order.is_a?(Order::Disband)

        contested.include?(order) ? :bounced : :succeeded
      end

      # One implied Disband for each dislodged unit with no legal order, by province (the
      # position keeps its dislodged units in that order).
      def implied_outcomes(position, followed)
        position.dislodged_units.reject { |entry| followed.key?(entry.unit.location.province) }.map do |entry|
          disband = Order::Disband.new(power: entry.unit.power, at: entry.unit.location.province)
          Outcome.new(order: disband, result: :disbanded, submitted: false, dislodged: false)
        end
      end

      # The units that weren't dislodged, plus each retreater at its destination; nothing is pending.
      def next_position(position, placed)
        moved = placed.map do |order|
          entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
          Unit.new(power: order.power, type: entry.unit.type, location: order.destination)
        end
        Position.new(map: position.map, season: position.season, year: position.year, phase: :retreat,
                     units: position.units + moved, ownership: position.ownership,
                     dislodged_units: [], standoffs: [])
      end
    end
    private_constant :AdjudicateRetreat
  end
end
