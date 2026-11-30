# frozen_string_literal: true

require_relative "adjudicator/version"
require_relative "adjudicator/errors"
require_relative "adjudicator/map"
require_relative "adjudicator/shape"
require_relative "adjudicator/location"
require_relative "adjudicator/unit"
require_relative "adjudicator/dislodged_unit"
require_relative "adjudicator/position"
require_relative "adjudicator/adjustment_count"
require_relative "adjudicator/order"
require_relative "adjudicator/check_result"
require_relative "adjudicator/reach"
require_relative "adjudicator/check"
require_relative "adjudicator/retreats"
require_relative "adjudicator/adjustments"
require_relative "adjudicator/next_phase"
require_relative "adjudicator/legal_orders"
require_relative "adjudicator/outcome"
require_relative "adjudicator/adjudication"
require_relative "adjudicator/resolver"
require_relative "adjudicator/adjudicate_retreat"
require_relative "adjudicator/adjudicate_adjustment"
require_relative "adjudicator/adjudicate"
require_relative "adjudicator/phase_step"

module Trucebearer
  # The rules engine: checks orders and adjudicates each phase of a game turn.
  module Adjudicator
    # Checks one order against a position and says whether it is legal, with the first
    # reason it is not (docs/interface.md, "Checking an order"). Raises InvalidInput only for
    # an argument that is not a position or an order; a broken rule is a result, never an error.
    def self.check(position, order) = Check.call(position, order)

    # Lists every order that is legal for one unit, in a fixed order (docs/interface.md,
    # "Legal orders"). Empty when the position isn't in a movement phase or the unit isn't on
    # the board. Raises InvalidInput only for an argument of the wrong class.
    def self.legal_orders(position, unit) = LegalOrders.call(position, unit)

    # Lists where a dislodged unit may retreat to (docs/interface.md, "Retreats"): the locations,
    # sorted by province and then coast. Empty when the position isn't in the retreat phase or the
    # unit isn't one of its dislodged units. Raises InvalidInput only for an argument of the wrong class.
    def self.retreat_options(position, unit) = Retreats.options(position, unit)

    # Adjudicates a movement, retreat or adjustment phase, by the position's phase (docs/interface.md,
    # "Adjudicating a movement phase", "Retreats" and "Adjustments"). For a movement phase: one
    # outcome for every order, then an implied hold for every unit that has none, and the
    # position after the moves. Raises InvalidInput for an argument of the wrong class, or (in a
    # movement or retreat phase) one power giving two orders for one province; a broken rule is an
    # outcome, never an error. A convoy paradox is flagged, and
    # settled by Szykman's rule (docs/ruleset.md, 4.A.2).
    def self.adjudicate(position, orders) = Adjudicate.call(position, orders)

    # How many units each power may build or must disband (docs/interface.md, "Adjustments"): seven
    # AdjustmentCount values sorted by power. Works for a position of any phase.
    def self.adjustment_counts(position) = Adjustments.counts(position)

    # Updates supply-center ownership after a fall (docs/interface.md, "Adjustments"): each center that
    # holds a unit goes to that unit's power. A spring position is returned unchanged.
    def self.capture_centers(position) = Adjustments.capture_centers(position)

    # Lists the legal Build orders of one power in an adjustment position (docs/interface.md, "Adjustments"),
    # by province, army before fleet, then coast. Empty when the position isn't in the adjustment phase or the
    # power has no builds due. Raises InvalidInput only for an argument of the wrong class.
    def self.legal_builds(position, power) = Adjustments.legal_builds(position, power)

    # Works out the phase that follows the one that has just been adjudicated (docs/interface.md, "The next phase"):
    # a NextPhase with the position to play, the power that has won alone (or nil) and the phase skipped
    # (:adjustment or nil). Raises InvalidInput only for an argument that is not a position, and for a
    # position in the movement phase, which is never the end of a phase.
    def self.next_phase(position) = PhaseStep.call(position)
  end
end
