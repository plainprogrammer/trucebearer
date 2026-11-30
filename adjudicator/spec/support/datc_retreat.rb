# frozen_string_literal: true

require "yaml"
require_relative "datc"

# Reads the hand-written retreat fixtures in spec/datc/retreat/ (one YAML file per case, named by
# its DATC section number). A fixture starts from the movement phase, so the retreat position is
# produced by TA.adjudicate and checked against what the fixture says.
#
#   case, summary        the section number and a sentence in our own words
#   position.units       the movement position: {power, type, at}
#   orders               the movement orders: [{order: {...}}]
#   dislodged            the retreat position's dislodged units: {power, type, at, from, by_convoy,
#                        options: ["gas", "spa/nc"]}; options are what TA.retreat_options must give
#   standoffs            the provinces left empty by a standoff (default none)
#   retreats             the retreat orders: [{order, check: {legal, reason}, result}]
#   after.units          every unit once the retreat phase is resolved
module DatcRetreat
  Case = Data.define(:id, :position, :orders, :dislodged, :standoffs, :retreats, :after)
  Dislodged = Data.define(:entry, :options)
  Retreat = Data.define(:order, :expected, :result)

  DIR = File.expand_path("../datc/retreat", __dir__)
  IDS = ((1..17).map { |n| "6.H.#{n}" } + ["6.F.7"]).sort.freeze
  TOP_KEYS = %w[case summary position orders dislodged standoffs retreats after].freeze
  TOP_REQUIRED = %w[case summary position orders dislodged after].freeze
  RESULTS = %w[void bounced succeeded disbanded].freeze

  module_function

  def files = Dir[File.join(DIR, "*.yml")].sort

  def load_all = files.map { |path| load_file(path) }

  def load_file(path)
    parse(YAML.safe_load_file(path, permitted_classes: [], aliases: false), File.basename(path, ".yml"))
  end

  def parse(data, name)
    mapping!(data, name, "the file")
    Datc.keys!(data, TOP_KEYS, TOP_REQUIRED, name, "the top level")
    Datc.fail!(name, "\"case\" is #{data["case"].inspect}, which doesn't match the file name") unless data["case"] == name
    position = movement_position(data["position"], name)
    orders = Array(data["orders"]).map do |entry|
      mapping!(entry, name, "an order entry")
      Datc.keys!(entry, %w[order], %w[order], name, "an order entry")
      Datc.build_order(entry["order"], name)
    end
    dislodged = Array(data["dislodged"]).map { |entry| build_dislodged(entry, name) }
                                         .sort_by { |item| item.entry.unit.location.province }
    retreats = Array(data["retreats"]).map { |entry| build_retreat(entry, name) }
    mapping!(data["after"], name, "\"after\"")
    Datc.keys!(data["after"], %w[units], %w[units], name, "\"after\"")
    after = Array(data["after"]["units"]).map { |unit| Datc.build_unit(unit, name) }
    Case.new(id: name, position: position, orders: orders, dislodged: dislodged,
             standoffs: Array(data["standoffs"]).map(&:to_sym).sort, retreats: retreats, after: after)
  end

  def mapping!(value, name, what)
    Datc.fail!(name, "#{what} must be a mapping, got #{value.inspect}") unless value.is_a?(Hash)
  end

  def movement_position(data, name)
    Datc.fail!(name, "\"position\" must be a mapping") unless data.is_a?(Hash)
    Datc.keys!(data, %w[units], %w[units], name, "\"position\"")
    Board.position(*Array(data["units"]).map { |unit| Datc.build_unit(unit, name) })
  rescue TA::InvalidInput => e
    Datc.fail!(name, "bad position: #{e.message}")
  end

  def build_dislodged(entry, name)
    mapping!(entry, name, "a dislodged unit")
    Datc.keys!(entry, %w[power type at from by_convoy options], %w[power type at from options], name, "a dislodged unit")
    unit = Datc.build_unit(entry.slice("power", "type", "at"), name)
    convoy = entry.fetch("by_convoy", false)
    Datc.fail!(name, "\"by_convoy\" must be true or false, got #{convoy.inspect}") unless [true, false].include?(convoy)
    Dislodged.new(entry: TA::DislodgedUnit.new(unit: unit, attacker_from: entry["from"].to_sym, by_convoy: convoy),
                  options: Array(entry["options"]).map { |text| Board.loc(text) })
  rescue TA::InvalidInput => e
    Datc.fail!(name, "bad dislodged unit #{entry.inspect}: #{e.message}")
  end

  def build_retreat(entry, name)
    mapping!(entry, name, "a retreat entry")
    Datc.keys!(entry, %w[order check result], %w[order check result], name, "a retreat entry")
    Datc.fail!(name, "unknown result #{entry["result"].inspect}") unless RESULTS.include?(entry["result"])
    Retreat.new(order: Datc.build_order(entry["order"], name), expected: Datc.build_check(entry["check"], name),
                result: entry["result"].to_sym)
  end

  # What resolving the retreats must give, from the fixture alone: the submitted orders as
  # written, then an implied disband for each dislodged unit that has no legal order.
  def expected_outcomes(kase)
    submitted = kase.retreats.map do |item|
      TA::Outcome.new(order: item.order, result: item.result, submitted: true, dislodged: false)
    end
    legal = kase.retreats.select { |item| item.expected.legal }.map(&:order)
    implied = kase.dislodged.reject do |item|
      unit = item.entry.unit
      legal.any? { |order| order.at == unit.location.province && order.power == unit.power }
    end
    submitted + implied.map do |item|
      unit = item.entry.unit
      TA::Outcome.new(order: O::Disband.new(power: unit.power, at: unit.location.province), result: :disbanded,
                      submitted: false, dislodged: false)
    end
  end

  # The position once the retreat phase is resolved.
  def expected_position(kase)
    TA::Position.from_h(kase.position.to_h.merge("phase" => "retreat", "units" => kase.after.map(&:to_h),
                                                 "dislodged_units" => [], "standoffs" => []))
  end
end
