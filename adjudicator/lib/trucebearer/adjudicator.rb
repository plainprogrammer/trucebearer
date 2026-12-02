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

# Trucebearer is a mobile-first web app for playing a board game around a physical table.
# Its rules engine lives in {Trucebearer::Adjudicator}.
module Trucebearer
  # The rules engine: checks orders and adjudicates each phase of a game turn.
  #
  # Everything that crosses the boundary is an immutable value object, and the entry points are
  # the module functions below. Their behavior is the contract in docs/interface.md; these tags
  # give the types, the raises and the section to read. Maps are data (docs/map-format.md) and
  # the algorithm is described in docs/algorithm.md.
  module Adjudicator
    # Checks one order against a position and says whether it is legal, with the first reason it
    # is not (docs/interface.md, "Checking an order"). A broken rule is a result, never an error.
    #
    # @param position [Position] the position the order is judged against
    # @param order [Order] one of the nine order classes in {Order}
    # @return [CheckResult] legal with no reason, or illegal with exactly one reason
    # @raise [InvalidInput] when +position+ is not a {Position} or +order+ is not an order
    def self.check(position, order) = Check.call(position, order)

    # Lists every order that is legal for one unit, in a fixed order (docs/interface.md,
    # "Legal orders"). In a movement phase that is a hold, moves, supports and convoys; in a retreat
    # phase the disband and the retreats of a dislodged unit; in an adjustment phase the disband of
    # a unit that must go. Empty when the unit isn't on the board (or isn't one of the dislodged
    # units of a retreat position) or has no legal order in that phase.
    #
    # @param position [Position] the position to list orders in
    # @param unit [Unit] a unit that stands on the board in +position+ (a dislodged unit, in a retreat position)
    # @return [Array<Order>] the legal orders of +unit+ in the documented order; each one passes {check}; a new Array the caller owns
    # @raise [InvalidInput] when +position+ is not a {Position} or +unit+ is not a {Unit}
    def self.legal_orders(position, unit) = LegalOrders.call(position, unit)

    # Lists where a dislodged unit may retreat to (docs/interface.md, "Retreats"): the locations,
    # sorted by province and then coast. Empty when the position isn't in the retreat phase or the
    # unit isn't one of its dislodged units.
    #
    # @param position [Position] a position in the retreat phase
    # @param unit [Unit] the unit of one of the position's dislodged units
    # @return [Array<Location>] where the unit may retreat to; empty means it will be disbanded
    # @raise [InvalidInput] when +position+ is not a {Position} or +unit+ is not a {Unit}
    def self.retreat_options(position, unit) = Retreats.options(position, unit)

    # Adjudicates a movement, retreat or adjustment phase, by the position's phase
    # (docs/interface.md, "Adjudicating a movement phase", "Retreats" and "Adjustments"). For a
    # movement phase the result holds one outcome for every order, then an implied hold for every
    # unit that has none, and the position after the moves. A broken rule is an outcome, never an
    # error. A convoy paradox is flagged and settled by Szykman's rule (docs/ruleset.md, 4.A.2).
    #
    # @param position [Position] the position to adjudicate, in any of the three phases
    # @param orders [Array<Order>] every order given in the phase
    # @return [Adjudication] the outcomes, the paradox flag and the position that follows
    # @raise [InvalidInput] when +position+ is not a {Position}, +orders+ is not an Array of
    #   orders, or (in a movement or retreat phase) one power gives two orders for one province
    def self.adjudicate(position, orders) = Adjudicate.call(position, orders)

    # How many units each power may build or must disband (docs/interface.md, "Adjustments").
    # Works for a position of any phase.
    #
    # @param position [Position] any position
    # @return [Array<AdjustmentCount>] seven counts, sorted by power
    # @raise [InvalidInput] when +position+ is not a {Position}
    def self.adjustment_counts(position) = Adjustments.counts(position)

    # Updates supply-center ownership after a fall (docs/interface.md, "Adjustments"): each center
    # that holds a unit goes to that unit's power. A spring position is returned unchanged.
    #
    # @param position [Position] any position
    # @return [Position] the position with its ownership updated
    # @raise [InvalidInput] when +position+ is not a {Position}
    def self.capture_centers(position) = Adjustments.capture_centers(position)

    # Lists the legal Build orders of one power in an adjustment position (docs/interface.md,
    # "Adjustments"), by province, army before fleet, then coast. Empty when the position isn't in
    # the adjustment phase or the power has no builds due.
    #
    # @param position [Position] a position in the adjustment phase
    # @param power [Symbol] a power identifier such as +:france+
    # @return [Array<Order::Build>] the legal builds of +power+
    # @raise [InvalidInput] when +position+ is not a {Position} or +power+ is not a power identifier
    def self.legal_builds(position, power) = Adjustments.legal_builds(position, power)

    # Works out the phase that follows the one that has just been adjudicated (docs/interface.md,
    # "The next phase"): the position to play, the power that has won alone (or nil) and the phase
    # skipped (:adjustment or nil).
    #
    # @param position [Position] the position of an adjudication's result
    # @return [NextPhase] the position to play next, the winner and what was skipped
    # @raise [InvalidInput] when +position+ is not a {Position}, or is in the movement phase,
    #   which is never the end of a phase
    def self.next_phase(position) = PhaseStep.call(position)
  end
end
