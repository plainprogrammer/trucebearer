# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # An army or a fleet on the board. Carries no format (it only appears nested).
    Unit = Data.define(:power, :type, :location) do
      include Shape::Marshalable

      # Builds an army or a fleet standing on the board.
      #
      # @param power [Symbol] the power that owns it, such as +:france+
      # @param type [Symbol] +:army+ or +:fleet+
      # @param location [Location] where it stands; an army names no coast, and a fleet names one exactly when its province has split coasts
      # @raise [InvalidInput] when a field has the wrong type or the unit cannot stand there (an army at sea, a fleet inland)
      def initialize(power:, type:, location:)
        Shape.symbol_of(power, Shape::POWERS, "power", "power")
        Shape.symbol_of(type, Shape::UNIT_TYPES, "type", "unit type")
        Shape.instance_of!(location, Location, "location")
        check_placement(type, location)
        super
      end

      # Converts the object to its hash form, which can be written as JSON (docs/interface.md, "Value objects").
      #
      # @return [Hash{String => Object}] the hash form; it carries no +"format"+ key, since it only appears nested
      def to_h
        { "power" => power.to_s, "type" => type.to_s, "location" => location.to_h }
      end

      # Rebuilds a Unit from its hash form, the shape +JSON.parse+ returns (docs/interface.md, "Value objects").
      #
      # @param hash [Hash] exactly the hash form +to_h+ gives, with string keys and string identifiers
      # @return [Unit]
      # @raise [InvalidInput] when the hash is malformed, has a missing or unknown key, or describes an impossible object
      def self.from_h(hash)
        Shape.keys!(hash, %w[power type location])
        new(power: Shape.text_of(hash["power"], Shape::POWERS, "power", "power"),
            type: Shape.text_of(hash["type"], Shape::UNIT_TYPES, "type", "unit type"),
            location: Location.from_h(hash["location"]))
      end

      private

      def check_placement(type, location)
        province = Map.classic.province(location.province)
        if type == :army
          raise InvalidInput, "an army cannot stand on a sea province: #{location.inspect}" if province.type == :sea
          raise InvalidInput, "an army's location must not name a coast: #{location.inspect}" if location.coast
        else
          raise InvalidInput, "a fleet cannot stand on an inland province: #{location.inspect}" if province.type == :inland
          if location.coast.nil? && !province.coasts.empty?
            raise InvalidInput, "a fleet on a split-coast province must name a coast: #{location.inspect}"
          end
        end
      end
    end
  end
end
