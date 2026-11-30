# frozen_string_literal: true

require "yaml"
require_relative "ruleset_table"

module DatcReportTools
  # "6.F.7" -> ["F", 7]: sections in order, numbers as numbers.
  def self.case_key(id)
    _chapter, section, number = id.split(".")
    [section, number.to_i]
  end

  # Writes docs/datc-compliance.md from the DATC fixtures, docs/ruleset.md and the case numbers of the reference copy.
  # It runs no case: that is the suite's job. It never copies a title or a sentence from the reference copy.
  class Report
    Fixture = Data.define(:id, :phase, :summary, :status)
    Case = Data.define(:id, :status, :description, :phases, :rows, :note)

    GLOBS = { movement: "*.yml", retreat: "retreat/*.yml", adjustment: "adjustment/*.yml" }.freeze
    ID_PATTERN = /\bid="(6\.[A-J]\.\d+)"/

    LABELS = { preferred: "Preferred", paradox: "Preferred, paradox rule", departure: "Departure",
               not_encoded: "Not encoded" }.freeze

    # The facts no fixture holds (FR-3), in the gem's own words.
    SECTIONS = {
      "6.A" => "legality of single orders and simple moves",
      "6.B" => "fleets, coasts and split-coast provinces",
      "6.C" => "moves in a circle",
      "6.D" => "support, cutting support and dislodging",
      "6.E" => "head-to-head moves and beleaguered garrisons",
      "6.F" => "convoy orders, routes and paradoxes",
      "6.G" => "moves to a neighbor that may go by sea",
      "6.H" => "retreats and disbands after a movement phase",
      "6.I" => "building units",
      "6.J" => "civil disorder and removing units"
    }.freeze
    NOT_ENCODED = {
      "6.B.9" => "A support names a province only, so the coast that the case turns on cannot be written in the order. " \
                 "See [the departures section](ruleset.md#departures-from-preferred-results), which lists 6.B.9."
    }.freeze
    DEPARTURE_ROWS = { "6.B.2" => "4.B.2", "6.B.12" => "4.B.6" }.freeze
    STATUS_NOTES = { departure: "The gem's result differs from the preferred one.",
                     paradox: "Settled by Szykman's rule." }.freeze
    SUPPORT_NOTE = "A support names a province only, never a coast, in this gem's orders; the case gives the " \
                   "preferred result under that rule (see [the departures section](ruleset.md#departures-from-preferred-results))."
    OWN_COAST_NOTE = "Encoded without the coast of the unit that is named, since a unit is named by its province; " \
                     "the case gives the preferred result (see [the departures section](ruleset.md#departures-from-preferred-results))."
    FLAG_CLEAR_NOTE = "Holds no convoy paradox under the rules the gem applies, so the paradox flag is clear."
    NOTES = (
      %w[6.B.7 6.B.8 6.B.15 6.B.16 6.B.17].to_h { |id| [id, SUPPORT_NOTE] }
        .merge(%w[6.B.10 6.B.11].to_h { |id| [id, OWN_COAST_NOTE] })
        .merge(%w[6.F.19 6.F.20 6.F.21 6.F.25 6.F.29].to_h { |id| [id, FLAG_CLEAR_NOTE] })
    ).freeze

    def self.for(root)
      new(fixtures_dir: File.join(root, "spec/datc"), ruleset_path: File.join(root, "docs/ruleset.md"),
          reference_path: File.join(root, "docs/reference/datc-v3.4.html"),
          output_path: File.join(root, "docs/datc-compliance.md"))
    end

    def initialize(fixtures_dir:, ruleset_path:, reference_path:, output_path:)
      @fixtures_dir = fixtures_dir
      @ruleset_path = ruleset_path
      @reference_path = reference_path
      @output_path = output_path
    end

    # One Case for each case number of the reference copy, in order.
    def cases
      @cases ||= build_cases
    end

    private

    # Case numbers, by the id pattern only; nothing else is taken from the reference copy.
    def case_ids
      @case_ids ||= File.read(@reference_path, encoding: "UTF-8").scan(ID_PATTERN).flatten.uniq
                        .sort_by { |id| DatcReportTools.case_key(id) }
    end

    def table
      @table ||= RulesetTable.new(File.read(@ruleset_path, encoding: "UTF-8"))
    end

    def fixtures
      GLOBS.flat_map do |phase, glob|
        Dir[File.join(@fixtures_dir, glob)].sort.map { |path| read_fixture(path, phase) }
      end
    end

    def read_fixture(path, phase)
      name = File.basename(path, ".yml")
      data = YAML.safe_load_file(path, permitted_classes: [], aliases: false)
      raise Error, "#{path}: case #{data["case"].inspect} does not match the file name" unless data["case"] == name
      raise Error, "#{path}: #{name} is not a case of the reference copy" unless case_ids.include?(name)

      departure = data["departure"] == true
      paradox = data["paradox"] == true
      raise Error, "#{path}: a fixture cannot be both a departure and a paradox case" if departure && paradox

      status = if departure then :departure elsif paradox then :paradox else :preferred end
      Fixture.new(id: name, phase: phase, summary: data["summary"].to_s.strip, status: status)
    end

    def build_cases
      by_id = fixtures.group_by(&:id)
      NOT_ENCODED.each_key do |id|
        raise Error, "not-encoded entry #{id} is not a case of the reference copy" unless case_ids.include?(id)
        raise Error, "not-encoded entry #{id} has a fixture" if by_id.key?(id)
      end
      case_ids.map { |id| build_case(id, by_id[id]) }
    end

    def build_case(id, group)
      return build_missing(id) if group.nil?

      statuses = group.map(&:status).uniq
      raise Error, "#{id}: its fixtures carry different statuses (#{statuses.join(", ")})" if statuses.size > 1

      status = statuses.first
      group = group.sort_by { |fixture| GLOBS.keys.index(fixture.phase) }
      Case.new(id: id, status: status, description: group.first.summary, phases: group.map(&:phase),
               rows: rows_for(id, status), note: NOTES[id] || STATUS_NOTES[status])
    end

    def build_missing(id)
      reason = NOT_ENCODED.fetch(id) { raise Error, "#{id} has no fixture and no entry in the not-encoded table" }
      Case.new(id: id, status: :not_encoded, description: "Not written as a fixture.", phases: [], rows: [], note: reason)
    end

    # The ruleset.md rows a case cites: the rows that name it, the row of its departure, the paradox row.
    def rows_for(id, status)
      rows = table.rows_citing(id)
      rows += departure_rows(id) if status == :departure
      rows << table.paradox_row if status == :paradox
      rows.uniq.sort_by { |row| table.rows.index(row) }
    end

    def departure_rows(id)
      cell = DEPARTURE_ROWS.fetch(id) { raise Error, "#{id} is a departure with no ruleset.md row in the report's table" }
      found = table.rows_with_section(cell)
      raise Error, "#{id}: docs/ruleset.md has no row whose DATC section cell is exactly #{cell}" unless found.size == 1

      found
    end
  end
end
