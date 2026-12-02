# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # What one power's adjustment phase asks of it: how many supply centers it owns, how many units
    # it has, and the builds or disbands that follow. A read-only query result derived from a
    # position (docs/interface.md, "Adjustments"): it has no hash form and no format.
    AdjustmentCount = Data.define(:power, :centers, :units, :builds, :disbands) do
      # Builds one power's count. +builds+ and +disbands+ must follow from +centers+ and +units+.
      #
      # @param power [Symbol] the power
      # @param centers [Integer] the supply centers it owns
      # @param units [Integer] the units it has on the board
      # @param builds [Integer] centers minus units when positive, else 0
      # @param disbands [Integer] units minus centers when positive, else 0
      # @raise [InvalidInput] when a field has the wrong type, is negative, or builds and disbands don't follow from centers and units
      def initialize(power:, centers:, units:, builds:, disbands:)
        Shape.symbol_of(power, Shape::POWERS, "power", "power")
        { centers: centers, units: units, builds: builds, disbands: disbands }.each do |name, value|
          Shape.integer!(value, name.to_s)
          raise InvalidInput, "#{name.inspect} must be 0 or more, got #{value.inspect}" if value.negative?
        end
        unless builds == [centers - units, 0].max && disbands == [units - centers, 0].max
          raise InvalidInput, "builds must be centers - units and disbands units - centers, whichever is positive, got #{[centers, units, builds, disbands].inspect}"
        end

        super
      end
    end
  end
end
