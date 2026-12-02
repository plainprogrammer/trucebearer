# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # The answer to checking one order. Storable: its hash form carries format.
    # A legal result has no reasons. An illegal one has exactly one.
    CheckResult = Data.define(:legal, :reasons) do
      include Shape::Marshalable

      # Builds the answer to checking one order.
      #
      # @param legal [Boolean] whether the order is legal
      # @param reasons [Array<Symbol>] empty when legal, otherwise exactly one rejection reason (see {REASONS})
      # @raise [InvalidInput] when a field has the wrong type, a reason is unknown, or +legal+ and +reasons+ disagree
      def initialize(legal:, reasons:)
        Shape.boolean!(legal, "legal")
        list = Shape.array!(reasons, "reasons")
        list.each { |reason| Shape.symbol_of(reason, CheckResult::REASONS, "reason", "rejection-reason") }
        if legal && !list.empty?
          raise InvalidInput, "a legal result has no reasons, got #{list.inspect}"
        elsif !legal && list.size != 1
          raise InvalidInput, "an illegal result has exactly one reason, got #{list.inspect}"
        end

        super(legal: legal, reasons: list.dup.freeze)
      end

      # Converts the object to its hash form, which can be written as JSON (docs/interface.md, "Value objects").
      #
      # @return [Hash{String => Object}] the hash form; it carries a +"format"+ key
      def to_h
        { "format" => Shape::FORMAT, "legal" => legal, "reasons" => reasons.map(&:to_s) }
      end

      # Rebuilds a CheckResult from its hash form, the shape +JSON.parse+ returns (docs/interface.md, "Value objects").
      #
      # @param hash [Hash] exactly the hash form +to_h+ gives, with string keys and string identifiers
      # @return [CheckResult]
      # @raise [InvalidInput] when the hash is malformed, has a missing or unknown key or +format+, or describes an impossible object
      def self.from_h(hash)
        Shape.format!(hash)
        Shape.keys!(hash, %w[format legal reasons])
        new(legal: Shape.boolean!(hash["legal"], "legal"),
            reasons: Shape.array!(hash["reasons"], "reasons").map do |reason|
              Shape.text_of(reason, CheckResult::REASONS, "reasons", "rejection-reason")
            end)
      end
    end

    # Every rejection reason, in the order of the tables in docs/interface.md. Internal:
    # the contract is the document, and a spec keeps the two equal.
    CheckResult::REASONS = %i[
      wrong_phase no_such_unit foreign_unit
      own_province not_reachable coast_not_allowed coast_required coast_unreachable
      not_army not_adjacent no_convoy_route
      same_province no_unit move_impossible
      not_fleet_at_sea bad_endpoints not_on_chain
      attacker_province occupied standoff
      no_builds_due not_home_center center_not_owned fleet_not_allowed no_disbands_due
    ].freeze
  end
end
