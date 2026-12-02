# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # A unit pushed out of its province, waiting to retreat. Carries no format.
    DislodgedUnit = Data.define(:unit, :attacker_from, :by_convoy) do
      include Shape::Marshalable

      # Builds a unit that has been pushed out of its province and waits to retreat.
      #
      # @param unit [Unit] the unit, at the location it was dislodged from
      # @param attacker_from [Symbol] the province the attack came from (never a coast)
      # @param by_convoy [Boolean] whether the attack came by sea
      # @raise [InvalidInput] when a field has the wrong type or names an unknown province
      def initialize(unit:, attacker_from:, by_convoy:)
        Shape.instance_of!(unit, Unit, "unit")
        Shape.symbol_of(attacker_from, Shape::PROVINCES, "attacker_from", "province")
        Shape.boolean!(by_convoy, "by_convoy")
        super
      end

      # Converts the object to its hash form, which can be written as JSON (docs/interface.md, "Value objects").
      #
      # @return [Hash{String => Object}] the hash form; it carries no +"format"+ key, since it only appears nested
      def to_h
        { "unit" => unit.to_h, "attacker_from" => attacker_from.to_s, "by_convoy" => by_convoy }
      end

      # Rebuilds a DislodgedUnit from its hash form, the shape +JSON.parse+ returns (docs/interface.md, "Value objects").
      #
      # @param hash [Hash] exactly the hash form +to_h+ gives, with string keys and string identifiers
      # @return [DislodgedUnit]
      # @raise [InvalidInput] when the hash is malformed, has a missing or unknown key, or describes an impossible object
      def self.from_h(hash)
        Shape.keys!(hash, %w[unit attacker_from by_convoy])
        new(unit: Unit.from_h(hash["unit"]),
            attacker_from: Shape.text_of(hash["attacker_from"], Shape::PROVINCES, "attacker_from", "province"),
            by_convoy: hash["by_convoy"])
      end
    end
  end
end
