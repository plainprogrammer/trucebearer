require "trucebearer/adjudicator"

# The one door to the rules engine gem. Every call to the gem is made here and nowhere
# else in the app. Callers get gem objects back, hand hash forms to the loaders, and never name a
# gem class (docs/gem-boundary.md, "The rules engine").
#
# The gem's objects (a position, an order, a unit, a check result, an adjudication) are immutable. They are described in the tags
# below as `Object` with their meaning in words, because naming the gem's classes outside this file is what the boundary spec
# forbids. The gem's interface is `adjudicator/docs/interface.md`.
module RulesEngine
  TA = Trucebearer::Adjudicator
  private_constant :TA

  # The gem's own error class under the app's constant: rescuing this catches what the gem raises.
  InvalidInput = TA::InvalidInput

  # The nine order classes of gem 0.3.0: the six of the movement phase, then retreat, disband and build.
  ORDER_CLASSES = [ TA::Order::Hold, TA::Order::Move, TA::Order::MoveViaConvoy, TA::Order::SupportHold, TA::Order::SupportMove,
                    TA::Order::Convoy, TA::Order::Retreat, TA::Order::Disband, TA::Order::Build ].freeze
  private_constant :ORDER_CLASSES

  # One power's adjustment numbers. The gem's AdjustmentCount has no hash form, so the app keeps these plain values and stores
  # nothing.
  #
  # @!attribute [r] power
  #   @return [String] the power's id
  # @!attribute [r] centers
  #   @return [Integer] the supply centers the power owns
  # @!attribute [r] units
  #   @return [Integer] the units the power has
  # @!attribute [r] builds
  #   @return [Integer] the builds due, 0 when none
  # @!attribute [r] disbands
  #   @return [Integer] the disbands due, 0 when none
  Count = Data.define(:power, :centers, :units, :builds, :disbands)

  class << self
    # The classic map's starting position (spring 1901, movement).
    #
    # @return [Object] a position
    def starting_position = TA::Map.classic.starting_position

    # The map's powers, each with an id (a symbol) and a name. The one place a power list comes from.
    #
    # @return [Array<Object>] the seven powers, each answering `id` and `name`, in the gem's order
    def powers = TA::Map.classic.powers

    # Checks one order against a position, looking at the position alone and never at other orders.
    #
    # @param position [Object] a position
    # @param order [Object] one of the gem's order objects
    # @return [Object] a check result answering `legal` and `reasons`
    # @raise [InvalidInput] when the order is not one the gem can check
    def check(position, order) = TA.check(position, order)

    # Whether an identifier names a province of the map. The one place a province list is read for the app.
    #
    # @param id [String, Symbol] a province identifier
    # @return [Boolean]
    def province?(id) = province_ids.include?(id.to_s)

    # The full name of a province ("Liverpool"), for labels.
    #
    # @param id [String, Symbol] a province identifier
    # @return [String]
    # @raise [InvalidInput] for an unknown province
    def province_name(id) = TA::Map.classic.province(id.to_sym).name

    # Whether an army could walk between two provinces. It marks a plain move only a convoy can make.
    #
    # @param from [String, Symbol] the province the army starts in
    # @param to [String, Symbol] the province it moves to
    # @return [Boolean]
    # @raise [InvalidInput] for an unknown province
    def army_adjacent?(from, to)
      TA::Map.classic.adjacent?(:army, TA::Location.new(province: from.to_sym), TA::Location.new(province: to.to_sym))
    end

    # Adjudicates a position with its orders. A movement phase, a retreat phase and an adjustment phase are all adjudicated; an
    # adjustment phase nobody ordered in is adjudicated with no orders, which applies civil disorder.
    #
    # @param position [Object] the phase's starting position
    # @param orders [Array<Object>] the gem's order objects, in a fixed order
    # @return [Object] an adjudication answering `outcomes`, `paradox` and `position`
    # @raise [InvalidInput] when the position or an order is not one the gem accepts
    def adjudicate(position, orders) = TA.adjudicate(position, orders)

    # What the gem works out after each phase: the next position, a solo winner, and :adjustment when that phase was skipped
    # (interface.md "The next phase"). Callers read position, winner and skipped from the result and name no gem class. It is a
    # pure function of the position an adjudication returned, so it gives the same answer every time it is asked.
    #
    # @param position [Object] the position an adjudication returned
    # @return [Object] a result answering `position`, `winner` and `skipped`
    # @raise [InvalidInput] when the argument is not a movement-phase position the gem can continue from
    def next_phase(position) = TA.next_phase(position)

    # The position with its supply-center ownership changed as the end of a fall changes it: every center that holds a unit goes to that unit's power,
    # a dislodged unit captures nothing, and a spring position comes back as it was (interface.md, "Ownership after a fall"). next_phase calls it
    # itself; the app asks for it alone only to count the centers of a draw declared before that step.
    #
    # @param position [Object] a position
    # @return [Object] the position after the change of ownership
    def capture_centers(position) = TA.capture_centers(position)

    # The same position with no dislodged units, for a board that is final: the standings do not count them and no retreat
    # will be ordered.
    #
    # @param position [Object] a position
    # @return [Object] the position without its dislodged units
    def without_dislodged(position) = rebuilt(position, dislodged_units: []) { :other }

    # The builds a power may legally give in an adjustment position, as the gem's order objects.
    #
    # @param position [Object] an adjustment position
    # @param power [String, Symbol] a power id
    # @return [Array<Object>] build orders, one for each free home center, unit type and coast; empty outside an adjustment phase or when no builds are due
    # @raise [InvalidInput] for an unknown power
    def legal_builds(position, power) = TA.legal_builds(position, power.to_sym)

    # How many builds and disbands each power is due in an adjustment position.
    #
    # @param position [Object] an adjustment position
    # @return [Array<Count>] one count for each power
    def adjustment_counts(position)
      TA.adjustment_counts(position).map do |count|
        Count.new(power: count.power.to_s, centers: count.centers, units: count.units, builds: count.builds, disbands: count.disbands)
      end
    end

    # The supply centers that win a game alone: the map's own threshold, never a number of the app's.
    #
    # @return [Integer]
    def victory_centers = TA::Map.classic.victory_centers

    # Every legal order of one unit in a position, in the gem's documented order. In a retreat position a dislodged unit's orders are
    # listed, with the disband first.
    #
    # @param position [Object] a position
    # @param unit [Object] a unit of that position
    # @return [Array<Object>] the gem's order objects
    def legal_orders(position, unit) = TA.legal_orders(position, unit)

    # Each loader takes an object of its kind (returned as it is), a string-keyed hash (rebuilt with
    # from_h) or nil (returned as nil). Anything else raises InvalidInput naming the value.
    #
    # @param value [Object, Hash, nil] a position, its hash form, or nil
    # @return [Object, nil] a position
    # @raise [InvalidInput] when the value is neither, or the hash is not a valid position
    def load_position(value) = coerce(value, "position", TA::Position, ->(h) { TA::Position.from_h(h) })

    # Loads one order (see {.load_position} for the rule).
    #
    # @param value [Object, Hash, nil] one of the nine order classes, its hash form, or nil
    # @return [Object, nil] an order
    # @raise [InvalidInput] when the value is neither, or the hash is not a valid order
    def load_order(value)
      coerce(value, "order", ->(v) { ORDER_CLASSES.any? { |c| c === v } }, ->(h) { TA::Order.from_h(h) })
    end

    # Loads one check result (see {.load_position} for the rule).
    #
    # @param value [Object, Hash, nil] a check result, its hash form, or nil
    # @return [Object, nil] a check result
    # @raise [InvalidInput] when the value is neither, or the hash is not a valid check result
    def load_check_result(value) = coerce(value, "check result", TA::CheckResult, ->(h) { TA::CheckResult.from_h(h) })

    # Loads one adjudication (see {.load_position} for the rule).
    #
    # @param value [Object, Hash, nil] an adjudication, its hash form, or nil
    # @return [Object, nil] an adjudication
    # @raise [InvalidInput] when the value is neither, or the hash is not a valid adjudication
    def load_adjudication(value) = coerce(value, "adjudication", TA::Adjudication, ->(h) { TA::Adjudication.from_h(h) })

    private

    def province_ids = @province_ids ||= TA::Map.classic.provinces.to_set { |province| province.id.to_s }

    def coerce(value, name, kind, build)
      return nil if value.nil?
      return value if kind === value
      raise InvalidInput, "a #{name} must be a #{name}, a Hash or nil, got #{value.inspect}" unless value.is_a?(Hash)

      build.call(value)
    end
  end

  # ---- Editing a position ----
  # The host's hand edits of the open phase's position. Each builds a new position through the gem, which decides what is possible. A
  # refusal is explained from what the gem documents (the stage that raised, and the map's province types and coasts), never from the
  # text of its messages. One contiguous block, because #29 edits this file too.

  # A hand edit the gem refused or the app could not apply. The reason is a symbol whose sentence is in docs/behavior/board.md, "The position editor"; the message is the symbol's
  # name: neither carries the gem's message, a position or an order.
  class EditRefused < StandardError
    # @return [Symbol] why the edit was refused (the sentences are in docs/behavior/board.md, "The position editor")
    attr_reader :reason

    # @param reason [Symbol] why the edit was refused
    def initialize(reason)
      @reason = reason
      super(reason.to_s)
    end
  end

  # One province of the map, as the editor's forms need it.
  #
  # @!attribute [r] id
  #   @return [String] the province identifier
  # @!attribute [r] name
  #   @return [String] the full name
  # @!attribute [r] coasts
  #   @return [Array<String>] the coasts a fleet can stand on there, empty for most provinces
  ProvinceInfo = Data.define(:id, :name, :coasts)

  # The position editor's side of the engine (docs/behavior/board.md, "The position editor"): lists for the forms, and one method for
  # each hand edit. It is extended onto {RulesEngine}, so the methods are called on the engine.
  module Editing
    # The provinces of the map.
    #
    # @return [Array<ProvinceInfo>]
    def provinces = @provinces ||= TA::Map.classic.provinces.map { |p| ProvinceInfo.new(id: p.id.to_s, name: p.name, coasts: p.coasts.map(&:to_s)) }

    # The supply centers of the map.
    #
    # @return [Array<String>] province identifiers
    def supply_centers = @supply_centers ||= TA::Map.classic.supply_centers.map(&:to_s)

    # The three coast identifiers the map has anywhere, sorted.
    #
    # @return [Array<String>]
    def coasts = provinces.flat_map(&:coasts).uniq.sort

    # Adds one unit to a position.
    #
    # @param position [Object] a position
    # @param power [String] a power id
    # @param type [String] "army" or "fleet"
    # @param province [String] a province identifier
    # @param coast [String, nil] the coast a fleet stands on, nil otherwise
    # @return [Object] the new position
    # @raise [EditRefused] when the edit is refused (see {EditRefused#reason}): an occupied province, an unknown power or type, a coast the province lacks, or arguments that are not strings
    def add_unit(position, power:, type:, province:, coast:)
      unit = build_unit(power, type, province, coast)
      rebuilt(position, units: position.units + [ unit ]) { taken?(position, province) ? :province_taken : :other }
    end

    # Moves one unit to another province; its power and type do not change.
    #
    # @param position [Object] a position
    # @param from [String] the province the unit stands in now
    # @param province [String] the province it moves to
    # @param coast [String, nil] the coast a fleet stands on there, nil otherwise
    # @return [Object] the new position
    # @raise [EditRefused] when there is no unit in `from`, or the map cannot hold it in `province`
    def move_unit(position, from:, province:, coast:)
      old = unit_at(position, from)
      unit = build_unit(old.power.to_s, old.type.to_s, province, coast)
      rebuilt(position, units: position.units.reject { |u| u.equal?(old) } + [ unit ]) { taken?(position, province) ? :province_taken : :other }
    end

    # Removes the unit standing in a province.
    #
    # @param position [Object] a position
    # @param province [String] the province identifier
    # @return [Object] the new position
    # @raise [EditRefused] when no unit stands there
    def remove_unit(position, province:)
      old = unit_at(position, province)
      rebuilt(position, units: position.units.reject { |u| u.equal?(old) }) { :other }
    end

    # Sets the owner of one supply center. A nil power removes the entry (an unowned center is absent, interface.md "Position").
    #
    # @param position [Object] a position
    # @param center [String] a supply center identifier
    # @param power [String, nil] a power id, or nil for nobody
    # @return [Object] the new position
    # @raise [EditRefused] when `center` is not a supply center or `power` is not a power
    def set_owner(position, center:, power:)
      text!(center)
      text!(power, nil_ok: true)
      raise EditRefused.new(:other) unless RulesEngine.province?(center) && (power.nil? || power?(power))

      ownership = position.ownership.dup
      power ? ownership[center.to_sym] = power.to_sym : ownership.delete(center.to_sym)
      rebuilt(position, ownership: ownership) { supply_centers.include?(center) ? :other : :not_a_center }
    end

    # Sets the season and the year of a position.
    #
    # @param position [Object] a position
    # @param season [String] "spring" or "fall"
    # @param year [Integer]
    # @return [Object] the new position
    # @raise [EditRefused] when the season or the year is not one the gem accepts
    def set_date(position, season:, year:)
      text!(season)
      raise EditRefused.new(:other) unless year.is_a?(Integer)

      rebuilt(position, season: season.to_sym, year: year) { :other }
    end

    private

    # An argument that is not the text (or nil) it must be is a refusal, never a NoMethodError.
    def text!(value, nil_ok: false)
      raise EditRefused.new(:other) unless value.is_a?(String) || (nil_ok && value.nil?)
    end

    def power?(id) = RulesEngine.powers.any? { |power| power.id.to_s == id }

    def unit_at(position, province)
      text!(province)
      position.units.find { |u| u.location.province.to_s == province } || raise(EditRefused.new(:no_unit))
    end

    def taken?(position, province) = position.units.any? { |u| u.location.province.to_s == province }

    # Stage 0 (an unknown identifier) is :other; stage 1 builds the location; stage 2 builds the unit.
    def build_unit(power, type, province, coast)
      text!(power)
      text!(type)
      text!(province)
      text!(coast, nil_ok: true)
      raise EditRefused.new(:other) unless RulesEngine.province?(province) && power?(power) && %w[army fleet].include?(type)

      location = begin
        TA::Location.new(province: province.to_sym, coast: coast&.to_sym)
      rescue TA::InvalidInput
        raise EditRefused.new(coast ? :no_such_coast : :other)
      end
      begin
        TA::Unit.new(power: power.to_sym, type: type.to_sym, location: location)
      rescue TA::InvalidInput
        raise EditRefused.new(unit_reason(type, province, coast))
      end
    end

    def unit_reason(type, province, coast)
      info = TA::Map.classic.province(province.to_sym)
      if type == "army"
        return :army_at_sea if info.type == :sea
        return :army_coast if coast
      else
        return :fleet_inland if info.type == :inland
        return :fleet_needs_coast if coast.nil? && info.coasts.any?
      end
      :other
    end

    # Stage 3: the whole position. The block names the reason when the gem refuses it.
    def rebuilt(position, **changes)
      TA::Position.new(map: position.map, season: position.season, year: position.year, phase: position.phase, units: position.units,
                       ownership: position.ownership, dislodged_units: position.dislodged_units, standoffs: position.standoffs, **changes)
    rescue TA::InvalidInput
      raise EditRefused.new(yield)
    end
  end
  extend Editing
  private_constant :Editing
end
