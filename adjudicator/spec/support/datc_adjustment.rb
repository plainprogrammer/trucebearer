# frozen_string_literal: true

require "yaml"
require_relative "datc"
require_relative "adjusting"

# Reads the hand-written adjustment fixtures in spec/datc/adjustment/ (one YAML file per case, named by
# its DATC section number). A fixture holds an adjustment position and the orders given in it.
#
#   case, summary        the section number and a sentence in our own words
#   position.units       {power, type, at} ("stp/sc" names a coast)
#   position.ownership   {center: power}
#   counts               {power: {builds: n, disbands: n}}, the counts the fixture expects
#   orders               [{order, check: {legal, reason}, result}]; an order is the hash form without
#                        "format", `coast` optional for a build
#   implied              [{power, at}]: the disbands civil disorder adds, in province order
#   after.units          every unit once the phase is resolved
module DatcAdjustment
  Case = Data.define(:id, :position, :counts, :orders, :implied, :after)
  Item = Data.define(:order, :expected, :result)

  DIR = File.expand_path("../datc/adjustment", __dir__)
  IDS = ((1..7).map { |n| "6.I.#{n}" } + (1..12).map { |n| "6.J.#{n}" } + ["6.B.14"]).sort.freeze
  TOP_KEYS = %w[case summary position counts orders implied after].freeze
  TOP_REQUIRED = %w[case summary position counts after].freeze
  RESULTS = %w[void succeeded ignored disbanded].freeze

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
    Case.new(id: name, position: position(data["position"], name), counts: counts(data["counts"], name),
             orders: Array(data["orders"]).map { |entry| item(entry, name) },
             implied: Array(data["implied"]).map { |entry| implied(entry, name) },
             after: after(data["after"], name))
  end

  def mapping!(value, name, what)
    Datc.fail!(name, "#{what} must be a mapping, got #{value.inspect}") unless value.is_a?(Hash)
  end

  def position(data, name)
    mapping!(data, name, "\"position\"")
    Datc.keys!(data, %w[units ownership], %w[units ownership], name, "\"position\"")
    mapping!(data["ownership"], name, "\"ownership\"")
    units = Array(data["units"]).map { |unit| Datc.build_unit(unit, name) }
    ownership = data["ownership"].to_h { |center, power| [center.to_sym, power.to_sym] }
    Adjusting.adjustment_board(units: units, ownership: ownership)
  rescue TA::InvalidInput => e
    Datc.fail!(name, "bad position: #{e.message}")
  end

  def counts(data, name)
    mapping!(data, name, "\"counts\"")
    data.to_h do |power, fields|
      mapping!(fields, name, "a count")
      Datc.keys!(fields, %w[builds disbands], %w[builds disbands], name, "a count")
      [power.to_sym, fields.transform_keys(&:to_sym)]
    end
  end

  def item(entry, name)
    mapping!(entry, name, "an order entry")
    Datc.keys!(entry, %w[order check result], %w[order check result], name, "an order entry")
    Datc.fail!(name, "unknown result #{entry["result"].inspect}") unless RESULTS.include?(entry["result"])
    fields = entry["order"].is_a?(Hash) && entry["order"]["type"] == "build" ? { "coast" => nil }.merge(entry["order"]) : entry["order"]
    Item.new(order: Datc.build_order(fields, name), expected: Datc.build_check(entry["check"], name), result: entry["result"].to_sym)
  end

  def implied(entry, name)
    mapping!(entry, name, "an implied disband")
    Datc.keys!(entry, %w[power at], %w[power at], name, "an implied disband")
    O::Disband.new(power: entry["power"].to_sym, at: entry["at"].to_sym)
  rescue TA::InvalidInput, NoMethodError => e
    Datc.fail!(name, "bad implied disband #{entry.inspect}: #{e.message}")
  end

  def after(data, name)
    mapping!(data, name, "\"after\"")
    Datc.keys!(data, %w[units], %w[units], name, "\"after\"")
    Array(data["units"]).map { |unit| Datc.build_unit(unit, name) }
  end

  # What resolving the phase must give, from the fixture alone: the submitted orders as written, then
  # the implied disbands.
  def expected_outcomes(kase)
    kase.orders.map { |entry| TA::Outcome.new(order: entry.order, result: entry.result, submitted: true, dislodged: false) } +
      kase.implied.map { |order| TA::Outcome.new(order: order, result: :disbanded, submitted: false, dislodged: false) }
  end

  def expected_position(kase)
    TA::Position.from_h(kase.position.to_h.merge("units" => kase.after.map(&:to_h)))
  end
end
