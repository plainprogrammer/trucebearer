# frozen_string_literal: true

require "yaml"
require "trucebearer/adjudicator"
require_relative "board"

# Reads the hand-written scenarios in spec/next_phase/ (spec 038, Story 8): one YAML file for each, named
# by a number and a slug.
#
#   summary                        a sentence in our own words
#   given                          the position handed to TA.next_phase:
#     season, year, phase          as in the hash form
#     units                        [{power, type, at}] ("spa/nc" names a coast)
#     ownership                    {center: power}
#     owners                       {power: [center, ...]}, joined with `ownership` (a center may not be in both)
#     dislodged                    optional [{power, type, at, from, by_convoy}]
#     standoffs                    optional [province]
#   expect
#     position                     the string "same" (the given position comes back) or a mapping with the same
#                                  keys as `given`, in which `dislodged` and `standoffs` are optional
#     winner, skipped              a power or null, and "adjustment" or null
module NextPhaseFixtures
  class FormatError < StandardError; end

  Scenario = Data.define(:name, :summary, :given, :expected_position, :winner, :skipped)

  DIR = File.expand_path("../next_phase", __dir__)
  TOP = %w[summary given expect].freeze
  POSITION = %w[season year phase units ownership owners dislodged standoffs].freeze
  POSITION_REQUIRED = %w[season year phase units].freeze
  UNIT = %w[power type at].freeze
  DISLODGED = %w[power type at from by_convoy].freeze
  EXPECT = %w[position winner skipped].freeze

  module_function

  def files = Dir[File.join(DIR, "*.yml")].sort
  def load_all = files.map { |path| load_file(path) }

  def load_file(path)
    parse(YAML.safe_load_file(path, permitted_classes: [], aliases: false), File.basename(path, ".yml"))
  end

  def fail!(name, message) = raise(FormatError, "#{name}: #{message}")

  def keys!(hash, allowed, required, name, where)
    fail!(name, "#{where} must be a mapping, got #{hash.inspect}") unless hash.is_a?(Hash)
    (hash.keys - allowed).each { |key| fail!(name, "unknown key #{key.inspect} in #{where}") }
    (required - hash.keys).each { |key| fail!(name, "missing key #{key.inspect} in #{where}") }
  end

  def parse(data, name)
    keys!(data, TOP, TOP, name, "the top level")
    given = position(data["given"], name, "given")
    expect = data["expect"]
    keys!(expect, EXPECT, EXPECT, name, "\"expect\"")
    expected = expect["position"] == "same" ? given : position(expect["position"], name, "expect.position")
    Scenario.new(name: name, summary: data["summary"], given: given, expected_position: expected,
                 winner: expect["winner"]&.to_sym, skipped: expect["skipped"]&.to_sym)
  end

  def position(data, name, where)
    keys!(data, POSITION, POSITION_REQUIRED, name, where)
    ownership = (data["ownership"] || {}).to_h { |center, power| [center.to_sym, power.to_sym] }
    (data["owners"] || {}).each do |power, centers|
      centers.each do |center|
        fail!(name, "#{center} is given to two powers in #{where}") if ownership.key?(center.to_sym)
        ownership[center.to_sym] = power.to_sym
      end
    end
    units = data["units"].map { |unit| unit!(unit, name) }
    dislodged = (data["dislodged"] || []).map { |entry| dislodged!(entry, name) }
    TA::Position.new(map: "classic", season: data["season"].to_sym, year: data["year"], phase: data["phase"].to_sym, units: units,
                     ownership: ownership, dislodged_units: dislodged, standoffs: (data["standoffs"] || []).map(&:to_sym))
  rescue TA::InvalidInput, NoMethodError => e
    fail!(name, "bad position in #{where}: #{e.message}")
  end

  def unit!(unit, name)
    keys!(unit, UNIT, UNIT, name, "a unit")
    Board.unit(unit["power"].to_sym, unit["type"].to_sym, unit["at"])
  end

  def dislodged!(entry, name)
    keys!(entry, DISLODGED, DISLODGED, name, "a dislodged unit")
    TA::DislodgedUnit.new(unit: Board.unit(entry["power"].to_sym, entry["type"].to_sym, entry["at"]),
                          attacker_from: entry["from"].to_sym, by_convoy: entry["by_convoy"])
  end
end
