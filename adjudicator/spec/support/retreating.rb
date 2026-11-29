# frozen_string_literal: true

require_relative "board"
require_relative "adjudicating"

# Builders for the retreat specs: a retreat-phase position made by hand, and its orders.
module Retreating
  module_function

  # A dislodged unit: dislodged_unit(:italy, :army, "mar", :gas) is Italy's army in Marseilles,
  # dislodged by an attack from Gascony.
  def dislodged_unit(power, type, at, from, by_convoy: false)
    TA::DislodgedUnit.new(unit: Board.unit(power, type, at), attacker_from: from, by_convoy: by_convoy)
  end

  # A fall 1901 retreat position holding only these units.
  def retreat_position(units:, dislodged:, standoffs: [])
    TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: units, ownership: {},
                     dislodged_units: dislodged, standoffs: standoffs)
  end

  def rt(power, at, to) = O::Retreat.new(power: power, at: at, destination: Board.loc(to))
  def db(power, at) = O::Disband.new(power: power, at: at)
  def locations(*texts) = texts.map { |text| Board.loc(text) }
end

RSpec.configure { |config| config.include Retreating }
