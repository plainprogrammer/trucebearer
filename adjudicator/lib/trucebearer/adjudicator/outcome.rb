# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # What happened to one order in an adjudicated phase. Carries no format of its own: it
    # only appears inside an Adjudication, and its order keeps the order's own format.
    Outcome = Data.define(:order, :result, :submitted, :dislodged) do
      include Shape::Marshalable

      # Builds what happened to one order in an adjudicated phase.
      #
      # @param order [Order] the order, or the implied hold or disband
      # @param result [Symbol] one of {RESULTS}, and one the order's class can have
      # @param submitted [Boolean] false for an implied hold or disband
      # @param dislodged [Boolean] whether the unit that followed the order was dislodged
      # @raise [InvalidInput] when a field has the wrong type or the combination is impossible (docs/interface.md, "Impossible objects")
      def initialize(order:, result:, submitted:, dislodged:)
        unless Outcome::ALLOWED.key?(order.class)
          raise InvalidInput, "\"order\" must be one of the nine order classes, got #{order.inspect}"
        end
        Shape.symbol_of(result, Outcome::RESULTS, "result", "result")
        Shape.boolean!(submitted, "submitted")
        Shape.boolean!(dislodged, "dislodged")
        Outcome.check_combination!(order, result, submitted, dislodged)
        super
      end

      # Converts the object to its hash form, which can be written as JSON (docs/interface.md, "Value objects").
      #
      # @return [Hash{String => Object}] the hash form; it carries no +"format"+ key, since it only appears nested
      def to_h
        { "order" => order.to_h, "result" => result.to_s, "submitted" => submitted, "dislodged" => dislodged }
      end

      # Rebuilds a Outcome from its hash form, the shape +JSON.parse+ returns (docs/interface.md, "Value objects").
      #
      # @param hash [Hash] exactly the hash form +to_h+ gives, with string keys and string identifiers
      # @return [Outcome]
      # @raise [InvalidInput] when the hash is malformed, has a missing or unknown key, or describes an impossible object
      def self.from_h(hash)
        Shape.keys!(hash, %w[order result submitted dislodged])
        new(order: Order.from_h(hash["order"]),
            result: Shape.text_of(hash["result"], Outcome::RESULTS, "result", "result"),
            submitted: Shape.boolean!(hash["submitted"], "submitted"),
            dislodged: Shape.boolean!(hash["dislodged"], "dislodged"))
      end

      # The impossible outcomes of docs/interface.md: a result the order class doesn't have,
      # a void order that is dislodged, a retreat, disband or build that is dislodged, an implied outcome
      # that is not a held Hold or a disbanded Disband, and a move that succeeded and was dislodged.
      #
      # @private
      def self.check_combination!(order, result, submitted, dislodged)
        unless Outcome::ALLOWED.fetch(order.class).include?(result)
          raise InvalidInput, "an order of class #{order.class.name.split("::").last} cannot have the result #{result.inspect}"
        end
        raise InvalidInput, "a void order cannot be dislodged" if result == :void && dislodged
        if dislodged && (order.is_a?(Order::Retreat) || order.is_a?(Order::Disband) || order.is_a?(Order::Build))
          raise InvalidInput, "the outcome of a retreat, disband or build order is never dislodged, got #{order.inspect}"
        end
        if !submitted && !((order.is_a?(Order::Hold) && result == :held) || (order.is_a?(Order::Disband) && result == :disbanded))
          raise InvalidInput, "an implied hold is a Hold with the result :held, and an implied disband a Disband with the result :disbanded, got #{order.inspect} with #{result.inspect}"
        end
        return unless result == :succeeded && dislodged

        raise InvalidInput, "a unit whose move succeeded cannot be dislodged"
      end
    end

    # The eleven result symbols, in the order of docs/interface.md.
    Outcome::RESULTS = %i[void held no_route bounced succeeded unmatched cut given disrupted disbanded ignored].freeze

    # Which results each order class can have (docs/interface.md `### Outcomes`).
    Outcome::ALLOWED = {
      Order::Hold => %i[void held],
      Order::Move => %i[void no_route bounced succeeded],
      Order::MoveViaConvoy => %i[void no_route bounced succeeded],
      Order::SupportHold => %i[void unmatched cut given],
      Order::SupportMove => %i[void unmatched cut given],
      Order::Convoy => %i[void unmatched disrupted given],
      Order::Retreat => %i[void bounced succeeded],
      Order::Disband => %i[void disbanded ignored],
      Order::Build => %i[void succeeded ignored]
    }.freeze
  end
end
