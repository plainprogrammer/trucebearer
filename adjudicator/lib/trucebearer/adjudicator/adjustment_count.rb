# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # What one power's adjustment phase asks of it: how many supply centers it owns, how many units
    # it has, and the builds or disbands that follow. A read-only query result derived from a
    # position (docs/interface.md, "Adjustments"): it has no hash form and no format.
    AdjustmentCount = Data.define(:power, :centers, :units, :builds, :disbands) do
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
