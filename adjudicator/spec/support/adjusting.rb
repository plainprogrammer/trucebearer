# frozen_string_literal: true

require_relative "board"
require_relative "retreating"

# Builders for the adjustment specs: an adjustment-phase position made by hand, and its orders.
module Adjusting
  module_function

  # A fall 1901 adjustment position: `units` is a list of Board.unit values, `ownership` {center => power}.
  def adjustment_board(units: [], ownership: {}, season: :fall)
    TA::Position.new(map: "classic", season: season, year: 1901, phase: :adjustment, units: units,
                     ownership: ownership, dislodged_units: [], standoffs: [])
  end

  def bd(power, at, type, coast = nil) = O::Build.new(power: power, at: at, unit_type: type, coast: coast)
  def count_of(position, power) = TA.adjustment_counts(position).find { |entry| entry.power == power }
end

RSpec.configure { |config| config.include Adjusting }
