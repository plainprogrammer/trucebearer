# frozen_string_literal: true

module DatcReportTools
  class Error < StandardError; end

  # The Choices table of docs/ruleset.md, read as data. The report cites its rows; it never copies them.
  class RulesetTable
    # section: the exact text of the first cell. nth and of: which of the rows sharing that cell this is.
    Row = Data.define(:section, :question, :nth, :of)

    CASE_REFERENCE = /(?<![\d.])6\.([A-J])\.(\d+)(?:\s+to\s+6\.\1\.(\d+))?/

    attr_reader :rows

    def initialize(text)
      @rows = parse(text)
    end

    # The chapter 6 cases a section cell names: single ids, lists, and "X to Y" ranges within one section.
    def self.cases_named(cell)
      cell.scan(CASE_REFERENCE).flat_map do |letter, first, last|
        (first.to_i..(last || first).to_i).map { |number| "6.#{letter}.#{number}" }
      end
    end

    def rows_with_section(cell) = rows.select { |row| row.section == cell }

    def rows_citing(case_id) = rows.select { |row| self.class.cases_named(row.section).include?(case_id) }

    # The row that records the paradox rule: found by its question, not by its position, so the citation survives a reordering of the table.
    def paradox_row
      found = rows_with_section("4.A.2").select { |row| row.question.include?("convoy paradox") }
      unless found.size == 1
        raise Error, "docs/ruleset.md: expected exactly one 4.A.2 row about the convoy paradox, found #{found.size}"
      end

      found.first
    end

    private

    def parse(text)
      in_choices = false
      cells = text.each_line.filter_map do |line|
        if line.start_with?("## ")
          in_choices = line.chomp == "## Choices"
          next
        end
        next unless in_choices && line.start_with?("|")

        row = line.chomp.split("|", -1)[1..-2].map(&:strip)
        next if row[0] == "DATC section" || row[0].match?(/\A-+\z/)

        raise Error, "docs/ruleset.md: a Choices row has #{row.size} cells, not 4: #{line.chomp}" unless row.size == 4

        row
      end
      raise Error, "docs/ruleset.md: no rows found under \"## Choices\"" if cells.empty?

      totals = cells.map(&:first).tally
      seen = Hash.new(0)
      cells.map do |row|
        seen[row[0]] += 1
        Row.new(section: row[0], question: row[1], nth: seen[row[0]], of: totals[row[0]])
      end
    end
  end
end
