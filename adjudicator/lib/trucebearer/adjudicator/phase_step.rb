# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: the step between two phases (docs/interface.md `## The next phase`). It reads the
    # position as the end of a phase by the table "How each phase is read", and calls the adjustment code for the end of a fall.
    #
    # @private
    module PhaseStep
      module_function

      # TA.next_phase.
      def call(position)
        Shape.instance_of!(position, Position, "position")
        case position.phase
        when :movement
          raise InvalidInput, "a movement-phase position is not the end of a phase (TA.adjudicate returns a retreat-phase " \
                              "position), got #{position.season.inspect} #{position.year}"
        when :adjustment then spring_of_next_year(position)
        else retreat_ended(position)
        end
      end

      # The same board in another place in the calendar. Dislodged units and standoffs are dropped: only a
      # retreat position holds them, and an adjustment position doesn't need them.
      def moved(position, season: position.season, year: position.year, phase: position.phase, ownership: position.ownership)
        Position.new(map: position.map, season: season, year: year, phase: phase, units: position.units, ownership: ownership,
                     dislodged_units: [], standoffs: [])
      end

      def spring_of_next_year(position)
        NextPhase.new(position: moved(position, season: :spring, year: position.year + 1, phase: :movement), winner: nil, skipped: nil)
      end

      def retreat_ended(position)
        return NextPhase.new(position: position, winner: nil, skipped: nil) unless position.dislodged_units.empty?

        if position.season == :spring
          NextPhase.new(position: moved(position, season: :fall, phase: :movement), winner: nil, skipped: nil)
        else
          fall_ended(position)
        end
      end

      # The end of a year: capture, then the solo victory, then the adjustment phase or the next spring.
      def fall_ended(position)
        final = moved(Adjustments.capture_centers(position), phase: :retreat)
        winner = solo_winner(final)
        return NextPhase.new(position: final, winner: winner, skipped: nil) if winner

        adjustment = moved(final, phase: :adjustment)
        return NextPhase.new(position: adjustment, winner: nil, skipped: nil) if adjustment_due?(adjustment)

        NextPhase.new(position: moved(final, season: :spring, year: final.year + 1, phase: :movement), winner: nil, skipped: :adjustment)
      end

      # The power that owns at least the map's victory_centers (there can be only one: the map data makes the
      # threshold more than half), or nil.
      def solo_winner(position)
        threshold = Adjustments::MAP.victory_centers
        position.ownership.values.tally.find { |_, centers| centers >= threshold }&.first
      end

      # Some power must disband, or is owed a build that it can place (docs/ruleset.md, "When is an adjustment phase skipped?").
      def adjustment_due?(adjustment)
        Adjustments.counts(adjustment).any? do |count|
          count.disbands.positive? ||
            (count.builds.positive? && !Adjustments.legal_builds(adjustment, count.power).empty?)
        end
      end
    end
    private_constant :PhaseStep
  end
end
