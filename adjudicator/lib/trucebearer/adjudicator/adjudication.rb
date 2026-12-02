# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # The result of adjudicating a phase. Storable: its hash form carries format.
    Adjudication = Data.define(:outcomes, :paradox, :position) do
      include Shape::Marshalable

      # Builds the result of adjudicating a phase.
      #
      # @param outcomes [Array<Outcome>] submitted orders in the order given, then implied ones by province
      # @param paradox [Boolean] whether the orders held a convoy paradox
      # @param position [Position] the position that follows the phase
      # @raise [InvalidInput] when a field has the wrong type or the result is impossible (docs/interface.md, "Impossible objects")
      def initialize(outcomes:, paradox:, position:)
        list = Shape.list_of(outcomes, Outcome, "outcomes")
        Shape.boolean!(paradox, "paradox")
        Shape.instance_of!(position, Position, "position")
        Adjudication.check_list!(list, position)
        super(outcomes: list.dup.freeze, paradox: paradox, position: position)
      end

      # Converts the object to its hash form, which can be written as JSON (docs/interface.md, "Value objects").
      #
      # @return [Hash{String => Object}] the hash form; it carries a +"format"+ key
      def to_h
        { "format" => Shape::FORMAT, "outcomes" => outcomes.map(&:to_h), "paradox" => paradox, "position" => position.to_h }
      end

      # Rebuilds a Adjudication from its hash form, the shape +JSON.parse+ returns (docs/interface.md, "Value objects").
      #
      # @param hash [Hash] exactly the hash form +to_h+ gives, with string keys and string identifiers
      # @return [Adjudication]
      # @raise [InvalidInput] when the hash is malformed, has a missing or unknown key or +format+, or describes an impossible object
      def self.from_h(hash)
        Shape.format!(hash)
        Shape.keys!(hash, %w[format outcomes paradox position])
        new(outcomes: Shape.array!(hash["outcomes"], "outcomes").map { |outcome| Outcome.from_h(outcome) },
            paradox: Shape.boolean!(hash["paradox"], "paradox"),
            position: Position.from_h(hash["position"]))
      end

      # The impossible adjudications: a submitted outcome after an implied hold, implied holds
      # that are not in ascending order of province, and (outside an adjustment phase) two submitted
      # outcomes for one power and province (adjudication refuses that input).
      #
      # @private
      def self.check_list!(list, position)
        adjustment = position.phase == :adjustment
        submitted, implied = list.partition(&:submitted)
        first_implied = list.index { |outcome| !outcome.submitted }
        if first_implied && list[first_implied..].any?(&:submitted)
          raise InvalidInput, "an outcome of a submitted order comes after an implied hold"
        end
        unless adjustment
          Shape.unique!(submitted.map { |outcome| [outcome.order.power, outcome.order.at] },
                        "two submitted outcomes are for the same power and province")
        end
        provinces = implied.map { |outcome| outcome.order.at }
        unless provinces.each_cons(2).all? { |a, b| a < b }
          raise InvalidInput, "implied holds must be in ascending order of province, got #{provinces.inspect}"
        end
        check_phase!(list, adjustment)
      end

      # :ignored and a Build that did something belong to an adjustment phase; an adjustment phase has no implied hold.
      #
      # @private
      def self.check_phase!(list, adjustment)
        list.each do |outcome|
          if !adjustment && outcome.result == :ignored
            raise InvalidInput, "the result :ignored belongs to an adjustment phase, got #{outcome.order.inspect}"
          end
          if !adjustment && outcome.order.is_a?(Order::Build) && outcome.result != :void
            raise InvalidInput, "a build outcome other than :void belongs to an adjustment phase, got #{outcome.order.inspect}"
          end
          if adjustment && !outcome.submitted && outcome.order.is_a?(Order::Hold)
            raise InvalidInput, "an adjustment phase has no implied hold, got #{outcome.order.inspect}"
          end
        end
      end
    end
  end
end
