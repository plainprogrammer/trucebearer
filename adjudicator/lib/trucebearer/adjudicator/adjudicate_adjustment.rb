# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: resolves an adjustment phase (docs/interface.md `## Adjustments`). Called
    # by Adjudicate once the input is checked. Each order is checked alone; the legal ones are carried
    # out in the order given until a power's allowance is used up or the place or unit is taken; the
    # rest are :ignored. Then each power with disbands left loses units by the civil-disorder rule.
    #
    # @private
    module AdjudicateAdjustment
      MAP = Map.classic
      NAMES = MAP.provinces.to_h { |province| [province.id, province.name] }.freeze

      # province => the provinces it touches, by the army table or the fleet table, coasts dropped
      GRAPH = begin
        edges = Hash.new { |hash, key| hash[key] = Set.new }
        Reach::ARMY_STEPS.each { |from, tos| tos.each { |to| edges[from] << to; edges[to] << from } }
        Reach::FLEET_STEPS.each do |(from, _), tos|
          tos.each { |(to, _)| edges[from] << to; edges[to] << from }
        end
        edges.transform_values { |tos| tos.to_a.sort.freeze }.freeze
      end

      module_function

      def build(position, orders)
        reasons = orders.map { |order| Check.reason_for(position, order) }
        left = Adjustments.counts(position).to_h { |entry| [entry.power, { build: entry.builds, disband: entry.disbands }] }
        built = {}
        removed = {}
        results = orders.zip(reasons).map { |order, reason| reason ? :void : carry_out(order, left, built, removed) }
        implied = civil_disorder(position, left, removed)

        Adjudication.new(outcomes: submitted_outcomes(orders, results) + implied_outcomes(implied), paradox: false,
                         position: next_position(position, built.values, removed.keys + implied.map { |unit| unit.location.province }))
      end

      # A legal Build or Disband: carried out while the power has some left and the place or unit is free.
      def carry_out(order, left, built, removed)
        if order.is_a?(Order::Build)
          return :ignored unless left[order.power][:build].positive? && !built.key?(order.at)

          left[order.power][:build] -= 1
          built[order.at] = order
          :succeeded
        else
          return :ignored unless left[order.power][:disband].positive? && !removed.key?(order.at)

          left[order.power][:disband] -= 1
          removed[order.at] = order
          :disbanded
        end
      end

      # The units a power still owes, removed one at a time: the farthest from its owned centers first,
      # then fleets before armies, then by English name (DATC 4.D.8, ruleset.md).
      def civil_disorder(position, left, removed)
        left.flat_map do |power, owed|
          next [] unless owed[:disband].positive?

          reach = distances(position.ownership.select { |_, owner| owner == power }.keys)
          position.units.select { |unit| unit.power == power && !removed.key?(unit.location.province) }
                 .sort_by { |unit| [-reach.fetch(unit.location.province, Float::INFINITY), unit.type == :fleet ? 0 : 1, NAMES.fetch(unit.location.province)] }
                 .first(owed[:disband])
        end.sort_by { |unit| unit.location.province }
      end

      # province => fewest steps to any of the sources, over the province graph.
      def distances(sources)
        seen = sources.to_h { |province| [province, 0] }
        queue = sources.dup
        until queue.empty?
          here = queue.shift
          GRAPH.fetch(here, []).each do |there|
            next if seen.key?(there)

            seen[there] = seen[here] + 1
            queue << there
          end
        end
        seen
      end

      def submitted_outcomes(orders, results)
        orders.zip(results).map { |order, result| Outcome.new(order: order, result: result, submitted: true, dislodged: false) }
      end

      def implied_outcomes(units)
        units.map do |unit|
          Outcome.new(order: Order::Disband.new(power: unit.power, at: unit.location.province), result: :disbanded,
                      submitted: false, dislodged: false)
        end
      end

      def next_position(position, builds, gone)
        placed = builds.map do |order|
          Unit.new(power: order.power, type: order.unit_type, location: Location.new(province: order.at, coast: order.coast))
        end
        Position.new(map: position.map, season: position.season, year: position.year, phase: :adjustment,
                     units: position.units.reject { |unit| gone.include?(unit.location.province) } + placed,
                     ownership: position.ownership, dislodged_units: [], standoffs: [])
      end
    end
    private_constant :AdjudicateAdjustment
  end
end
