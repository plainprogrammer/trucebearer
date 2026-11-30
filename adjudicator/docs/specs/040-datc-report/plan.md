# Plan 040: Publish a DATC compliance report

**Spec:** `spec.md` v1.2.0 (Approved). **Plan review:** Opus round 1 (changes required: three one-line fixes to spec code and a phase reorder, all applied; nine non-blocking, all applied or recorded as Decisions 8 to 10). **Issue:** #40. **Branch:** `adjudicator/40-datc-report`.

Test first, with RSpec. Run `bundle exec rspec` from `adjudicator/` (baseline before any change: 3310 examples, 0 failures, about 44 s). Never run two test runs at once in the worktree. Only the files listed under "File structure" change; `lib/` and `docs/ruleset.md` do not.

## Goal

A generated page, `docs/datc-compliance.md`, with one row for each of the 176 DATC chapter 6 cases and a status that comes from the fixtures; a stdlib-only script `bin/datc_report` that writes it; and specs, run by `bundle exec rspec`, that fail when the page drifts, when a case is unaccounted for, when a citation or link is dead, or when the page's prose repeats eight words of the DATC reference copy.

## Pre-implementation gates

- **Simplicity.** Three components: `RulesetTable` (reads the Choices table), `Report` (reads fixtures and the reference copy, works out statuses, renders), and the `bin/datc_report` wrapper. No class beyond these, no dependency (`yaml` and `optparse` are the standard library; the specs use `fileutils`, `tmpdir`, `open3` and `cgi/escape`, all standard).
- **Anti-abstraction.** `Report` takes four paths and does the work itself. There is no formatter object and no template engine: the page is one heredoc plus small string helpers. The facts that no fixture holds are one constant table inside `Report` (FR-3), not a data file.
- **Integration first.** The contract is the page itself and the checks over it. Each phase writes its failing spec before its code, and the page is checked in only when the drift spec can pass.

## Decisions made in the plan (all inside the spec's text)

1. **File layout follows `bin/release_tools/`.** `bin/datc_report` (wrapper), `bin/datc_report_tools/ruleset_table.rb` and `bin/datc_report_tools/report.rb` (the code); specs in `spec/datc_report/`. None of it ships: the gemspec's `Dir[...]` takes only `lib`, `data`, `LICENSE`, `README.md` and `CHANGELOG.md`.
2. **Row identity.** A `ruleset.md` row is `Row(section, question, nth, of)`: `section` is the exact first cell, `nth` and `of` say which of the rows that share that cell it is. The page shows `nth of of` only when `of > 1`. Today three cells are shared more than once: `4.A.2`, `4.E.1`, `5.B.9` (and the "Our own contract choice" cells, which no case cites).
3. **The Szykman row** is found by the marker of FR-3: among the rows whose cell is exactly `4.A.2`, the one whose question contains "convoy paradox". Checked against the file: exactly one matches.
4. **Cases cited by the Choices table** (AC-3.4), computed from the file, today 21: 6.D.31, 6.G.19, 6.H.1 to 6.H.10, 6.H.13 to 6.H.17 (including 6.H.6, 6.H.10, 6.H.16 and 6.H.17, each named by two rows) and 6.I.3 to 6.I.6. The spec for the parser asserts this list so a change to `ruleset.md` that moves it is noticed.
5. **Reword for the two summaries** (FR-5, approved at Gate A): 6.H.5 becomes "A retreat into the province the attack came from is refused" and 6.H.15 becomes "A fleet's retreat to the far coast of its attacker's origin province is refused as well, because the whole province is closed". Both are checked by the strict AC-4.1 spec in Phase 4; if either still shares eight words, reword again until it does not (the check is the judge, not this text).
6. **The not-encoded reason** for 6.B.9, in the gem's words: "A support names a province only, so the coast that the case turns on cannot be written in the order."
7. **Anchors.** The page links `ruleset.md#choices`, `ruleset.md#departures-from-preferred-results`, `interface.md#datc-scope`, `interface.md#datc-scope-for-retreats` and `interface.md#datc-scope-for-adjustments`. All five headings exist today.

8. **Deviation from FR-4's wording, "one spec file".** The checks live in three spec files, split by what they read: `ruleset_table_spec.rb` (the parser, on text), `report_spec.rb` (the generator, on temporary copies) and `page_spec.rb` (the checked-in page, with the reference copy), plus one example added to `packaging_spec.rb`. Each AC is checked by `bundle exec rspec` all the same; the deviation is stated in the pull request.
9. **The reworded summaries come first (Phase 3, step 0)**, so that no commit of the branch holds a page that repeats eight words of the reference copy (AC-4.3). Red evidence for that step is a throwaway script kept in the scratchpad, outside the repository, that applies the check of AC-4.1 to every fixture's `summary`.
10. **AC-5.2's non-zero path is a review check.** The wrapper's "stale" branch (exit 1 and the message) is a three-line `warn` and `exit`; the implementation review runs it by hand on a fixture changed and restored. The in-process `current?` example already covers the stale test.

## File structure

| File | Change |
|---|---|
| `bin/datc_report_tools/ruleset_table.rb` (new) | `DatcReportTools::Error`, `RulesetTable` |
| `bin/datc_report_tools/report.rb` (new) | `DatcReportTools::Report` and the table of FR-3 |
| `bin/datc_report` (new, executable) | wrapper with `--check` |
| `docs/datc-compliance.md` (new, generated) | the page |
| `spec/datc_report/ruleset_table_spec.rb` (new) | Phase 1 |
| `spec/datc_report/report_spec.rb` (new) | Phases 2 and 3: statuses, errors on copies, idempotence, `--check` |
| `spec/datc_report/page_spec.rb` (new) | drift, coverage, counts, citations, links, no quoting |
| `spec/release_tools/packaging_spec.rb` | one example: the gem holds nothing of the report |
| `spec/datc/retreat/6.H.5.yml`, `spec/datc/retreat/6.H.15.yml` | `summary` line only |
| `README.md`, `docs/interface.md`, `AGENTS.md`, `CHANGELOG.md` | links and records (Phase 5); `docs/interface.md` also gets the AC-5.9 sentence |

## Phase 1: read the Choices table of `ruleset.md`

**Implements:** FR-2 (the row citation), FR-3 (the marker). **Satisfies:** AC-3.4, AC-3.5 (the lookup half), AC-2.6 (the half where a row is missing). **Files:** `bin/datc_report_tools/ruleset_table.rb`, `spec/datc_report/ruleset_table_spec.rb`.

Write the spec first and watch it fail (`LoadError`).

```ruby
# frozen_string_literal: true

require_relative "../../bin/datc_report_tools/ruleset_table"

RSpec.describe DatcReportTools::RulesetTable do
  let(:text) do
    <<~MD
      # Ruleset

      ## Choices

      | DATC section | Question, in our words | Option taken | Why |
      |---|---|---|---|
      | 4.A.2 | A question that is not about the paradox | x | y |
      | 4.A.2 | What does the engine do with a convoy paradox? | x | y |
      | 6.H.1 to 6.H.4 | q | x | y |
      | Rulebook, 6.I.3 to 6.I.6 | q | x | y |
      | 6.H.6, 6.H.9, 6.H.17 | q | x | y |
      | 4.B.2, 4.B.6 | q | x | y |
      | 4.B.2 | q | x | y |

      ## Departures from preferred results

      | 9.Z.9 | a table that is not the Choices table | x | y |
    MD
  end
  let(:table) { described_class.new(text) }

  it "reads only the rows under Choices, without the header or the separator" do
    expect(table.rows.map(&:section)).to eq(["4.A.2", "4.A.2", "6.H.1 to 6.H.4", "Rulebook, 6.I.3 to 6.I.6",
                                             "6.H.6, 6.H.9, 6.H.17", "4.B.2, 4.B.6", "4.B.2"])
  end

  it "numbers the rows that share a cell" do
    expect(table.rows.first(2).map { |row| [row.nth, row.of] }).to eq([[1, 2], [2, 2]])
    expect(table.rows_with_section("4.B.2").map { |row| [row.nth, row.of] }).to eq([[1, 1]])
  end

  it "matches a section cell exactly, so '4.B.2, 4.B.6' is not '4.B.2'" do
    expect(table.rows_with_section("4.B.2").size).to eq(1)
    expect(table.rows_with_section("4.B.6")).to be_empty
  end

  describe ".cases_named" do
    it "expands a range within one section, a list, and a mixed cell, and ignores other words" do
      expect(described_class.cases_named("6.H.1 to 6.H.4")).to eq(%w[6.H.1 6.H.2 6.H.3 6.H.4])
      expect(described_class.cases_named("6.H.6, 6.H.9, 6.H.17")).to eq(%w[6.H.6 6.H.9 6.H.17])
      expect(described_class.cases_named("Rulebook, 6.I.3 to 6.I.6")).to eq(%w[6.I.3 6.I.4 6.I.5 6.I.6])
      expect(described_class.cases_named("4.A.3, 5.B.9")).to eq([])
      expect(described_class.cases_named("Our own contract choice (spec 038)")).to eq([])
    end
  end

  it "lists the rows that name a case, in file order" do
    expect(table.rows_citing("6.H.6").map(&:section)).to eq(["6.H.6, 6.H.9, 6.H.17"])
    expect(table.rows_citing("6.I.5").map(&:section)).to eq(["Rulebook, 6.I.3 to 6.I.6"])
    expect(table.rows_citing("6.A.1")).to be_empty
  end

  describe "#paradox_row" do
    it "is the one 4.A.2 row whose question names the convoy paradox" do
      expect(table.paradox_row.nth).to eq(2)
    end

    it "raises when no row or two rows match" do
      none = described_class.new(text.sub("convoy paradox", "loop"))
      expect { none.paradox_row }.to raise_error(DatcReportTools::Error, /exactly one 4\.A\.2 row.*found 0/)
      two = described_class.new(text.sub("not about the paradox", "about a convoy paradox too"))
      expect { two.paradox_row }.to raise_error(DatcReportTools::Error, /found 2/)
    end
  end

  it "raises on a file with no Choices rows, and on a row of the wrong width" do
    expect { described_class.new("# Ruleset\n") }.to raise_error(DatcReportTools::Error, /no rows/)
    expect { described_class.new("## Choices\n\n| a | b |\n") }.to raise_error(DatcReportTools::Error, /has 2 cells, not 4/)
  end

  describe "the real docs/ruleset.md" do
    let(:real) { described_class.new(File.read(File.expand_path("../../docs/ruleset.md", __dir__), encoding: "UTF-8")) }

    it "has one row each for 4.B.2 and 4.B.6, and one paradox row" do
      expect(real.rows_with_section("4.B.2").size).to eq(1)
      expect(real.rows_with_section("4.B.6").size).to eq(1)
      expect(real.paradox_row.section).to eq("4.A.2")
    end

    it "names these chapter 6 cases in its first column (AC-3.4)" do
      named = real.rows.flat_map { |row| described_class.cases_named(row.section) }.uniq.sort
      expect(named).to eq(%w[6.D.31 6.G.19 6.H.1 6.H.10 6.H.13 6.H.14 6.H.15 6.H.16 6.H.17 6.H.2 6.H.3 6.H.4 6.H.5
                             6.H.6 6.H.7 6.H.8 6.H.9 6.I.3 6.I.4 6.I.5 6.I.6])
    end
  end
end
```

Then the code (`bin/datc_report_tools/ruleset_table.rb`):

```ruby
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

    # The row that records the paradox rule: found by its question, not by its position (FR-3).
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
```

**Verify:** `bundle exec rspec spec/datc_report/ruleset_table_spec.rb` (red, then green). **Commit:** "Read the Choices table of ruleset.md as data for the DATC report (#40)".

## Phase 2: statuses, accounting and the errors

**Implements:** FR-2 (reading, failing messages), FR-3. **Satisfies:** AC-1.1 (ids and order), AC-1.2, AC-1.3, AC-1.5, AC-2.3, AC-2.4, AC-2.5, AC-2.6, AC-2.7, AC-5.8. **Files:** `bin/datc_report_tools/report.rb` (the data half), `spec/datc_report/report_spec.rb`.

Spec first. The specs run on **copies** in a temporary folder, which is what AC-5.8 asks of the generator:

```ruby
# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"
require "yaml"
require_relative "../../bin/datc_report_tools/report"

RSpec.describe DatcReportTools::Report do
  root = File.expand_path("../..", __dir__)

  # Copies of the three inputs in a temporary folder, so a spec can alter them.
  around do |example|
    Dir.mktmpdir("datc-report") do |dir|
      @dir = dir
      FileUtils.cp_r(File.join(root, "spec/datc"), File.join(dir, "datc"))
      FileUtils.cp(File.join(root, "docs/ruleset.md"), File.join(dir, "ruleset.md"))
      FileUtils.cp(File.join(root, "docs/reference/datc-v3.4.html"), File.join(dir, "reference.html"))
      example.run
    end
  end

  let(:report_paths) do
    { fixtures_dir: File.join(@dir, "datc"), ruleset_path: File.join(@dir, "ruleset.md"),
      reference_path: File.join(@dir, "reference.html"), output_path: File.join(@dir, "out.md") }
  end
  let(:report) { described_class.new(**report_paths) }
  let(:cases) { report.cases.to_h { |kase| [kase.id, kase] } }

  it "accounts for the 176 cases of the reference copy, in section then numeric order" do
    expect(report.cases.size).to eq(176)
    ids = report.cases.map(&:id)
    expect(ids.first(3)).to eq(%w[6.A.1 6.A.2 6.A.3])
    expect(ids.index("6.A.2")).to be < ids.index("6.A.10")
    expect(ids.last).to eq("6.J.12")
    expect(ids).to eq(ids.sort_by { |id| DatcReportTools.case_key(id) })
  end

  it "counts 161 preferred, 12 paradox, 2 departures and 1 not encoded (AC-1.3)" do
    expect(report.cases.map(&:status).tally).to eq(preferred: 161, paradox: 12, departure: 2, not_encoded: 1)
    expect(report.cases.select { |kase| kase.status == :paradox }.map(&:id))
      .to eq(%w[6.F.14 6.F.15 6.F.16 6.F.17 6.F.18 6.F.22 6.F.23 6.F.24 6.F.26 6.F.27 6.F.28 6.G.11])
    expect(report.cases.select { |kase| kase.status == :departure }.map(&:id)).to eq(%w[6.B.2 6.B.12])
    expect(report.cases.select { |kase| kase.status == :not_encoded }.map(&:id)).to eq(%w[6.B.9])
  end

  it "takes the description from the fixture's own summary (AC-1.2)" do
    summary = YAML.safe_load_file(File.join(@dir, "datc/6.A.1.yml"), permitted_classes: [], aliases: false)["summary"]
    expect(cases["6.A.1"].description).to eq(summary)
  end

  it "lists the phases of a case with fixtures in two phases, movement first (AC-1.5)" do
    expect(cases["6.F.7"].phases).to eq(%i[movement retreat])
    expect(cases["6.B.14"].phases).to eq(%i[adjustment])
    expect(cases["6.B.9"].phases).to eq([])
  end

  it "cites the ruleset.md row that decides each departure, and the paradox row for a paradox case (AC-3.1, AC-3.3)" do
    expect(cases["6.B.2"].rows.map(&:section)).to eq(["4.B.2"])
    expect(cases["6.B.12"].rows.map(&:section)).to eq(["4.B.6"])
    expect(cases["6.F.14"].rows.map { |row| [row.section, row.nth] }).to eq([["4.A.2", 2]])
  end

  it "cites every row of the Choices table that names the case (AC-3.4)" do
    expect(cases["6.H.10"].rows.map(&:section)).to eq(["6.H.5, 6.H.10, 6.H.15, 6.H.16", "6.H.10"])
    expect(cases["6.D.31"].rows.map(&:section)).to eq(["6.D.31"])
    expect(cases["6.A.1"].rows).to be_empty
  end

  it "fails and names the case when a case has neither a fixture nor a not-encoded entry (AC-2.3)" do
    FileUtils.rm(File.join(@dir, "datc/6.A.1.yml"))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.A\.1 has no fixture and no entry/)
  end

  it "fails and names the entry when a not-encoded case has a fixture (AC-2.4)" do
    File.write(File.join(@dir, "datc/6.B.9.yml"), "case: \"6.B.9\"\nsummary: x\nposition: {}\norders: []\n")
    expect { report.cases }.to raise_error(DatcReportTools::Error, /not-encoded entry 6\.B\.9 has a fixture/)
  end

  it "fails and names the entry when a not-encoded entry names a case the reference lacks (AC-2.4)" do
    File.write(File.join(@dir, "reference.html"), File.read(File.join(@dir, "reference.html"), encoding: "UTF-8")
      .gsub('id="6.B.9"', 'id="6.B.9.gone"'))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /not-encoded entry 6\.B\.9 is not a case of the reference/)
  end

  it "fails and names the file when a fixture's case is not in the reference copy (AC-2.5)" do
    File.write(File.join(@dir, "datc/6.A.99.yml"), "case: \"6.A.99\"\nsummary: x\n")
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.A\.99\.yml.*not a case of the reference/)
  end

  it "fails when a file's case does not match its name" do
    File.write(File.join(@dir, "datc/6.A.1.yml"), "case: \"6.A.2\"\nsummary: x\n")
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.A\.1\.yml.*does not match/)
  end

  it "fails when a case's two fixtures carry different statuses (AC-2.7)" do
    path = File.join(@dir, "datc/retreat/6.F.7.yml")
    File.write(path, File.read(path, encoding: "UTF-8").sub("summary:", "paradox: true\nsummary:"))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.F\.7.*different statuses/)
  end

  it "fails when the ruleset.md row of a departure is renamed or removed (AC-2.6)" do
    path = File.join(@dir, "ruleset.md")
    File.write(path, File.read(path, encoding: "UTF-8").sub("| 4.B.6 |", "| 4.B.66 |"))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.B\.12.*4\.B\.6/)
  end

  it "fails when the Szykman row can no longer be found (AC-2.6)" do
    path = File.join(@dir, "ruleset.md")
    File.write(path, File.read(path, encoding: "UTF-8").gsub("convoy paradox", "loop"))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /exactly one 4\.A\.2 row/)
  end
end
```

(In the 4.B.6 example the replacement is of the first cell `| 4.B.6 |` only; the other row's cell is `4.B.2, 4.B.6`, which the exact match leaves alone. The paradox example also removes "convoy paradox" from the first row's question; none of the first row's words matter to the marker.)

Then the data half of `bin/datc_report_tools/report.rb`:

```ruby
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
```

(Rendering is added in Phase 3; the `output_path` is used there.) A not-encoded case's `note` is its reason, which also names its entry in the departures list (AC-3.2). An encoded case's note is its entry in `NOTES`, or else the one sentence of its status (`STATUS_NOTES`, for a departure or a paradox case).

**Verify:** `bundle exec rspec spec/datc_report` (the Phase 2 specs red, then green, with Phase 1's staying green). **Commit:** "Work out the status of each DATC case from the fixtures (#40)".

## Phase 3: reword two summaries, then render, write, check, and the page itself

**Implements:** FR-1, FR-2 (the script, `--check`, idempotence), FR-4 (drift), FR-5 (the two summaries, step 0). **Satisfies:** AC-1.1 (rows of the page), AC-1.4, AC-2.1, AC-2.2, AC-3.1, AC-3.2, AC-3.3, AC-3.6, AC-5.1, AC-5.2. **Files:** `spec/datc/retreat/6.H.5.yml` and `6.H.15.yml` (summary line only), `bin/datc_report_tools/report.rb` (render and write), `bin/datc_report`, `docs/datc-compliance.md`, `spec/datc_report/report_spec.rb` (more examples), `spec/datc_report/page_spec.rb` (new).

**Step 0, before anything else: the two summaries (FR-5, Decision 9).** Red evidence: run the throwaway check (the AC-4.1 rule over each fixture's `summary`) and see it report exactly `spec/datc/retreat/6.H.5.yml` and `spec/datc/retreat/6.H.15.yml`. Reword the `summary:` line, and only that line, in each (the wording of Decision 5):

```yaml
# spec/datc/retreat/6.H.5.yml, line 2
summary: "A retreat into the province the attack came from is refused"
# spec/datc/retreat/6.H.15.yml, line 2
summary: "A fleet's retreat to the far coast of its attacker's origin province is refused as well, because the whole province is closed"
```

Run the throwaway check again (no report), then `git diff --stat spec/datc/` (two files, one changed line each) and `bundle exec rspec spec/datc` (green: the retreat runner reads `summary` for nothing but its label). **Commit:** "Reword the summaries of 6.H.5 and 6.H.15 in our own words (#40)". The strict spec of Phase 4 then finds nothing.

Specs first. Added to `report_spec.rb`:

```ruby
  describe "the page" do
    let(:page) { report.render }

    it "says it is generated and how to regenerate it, and has one row for each of the 176 cases" do
      expect(page).to include("Generated by bin/datc_report")
      expect(page.scan(/^\| (6\.[A-J]\.\d+) \|/).flatten).to eq(report.cases.map(&:id))
    end

    it "shows the count of each status and the size of each section (AC-1.4)" do
      expect(page).to include("| Preferred | 161 |", "| Preferred, paradox rule | 12 |", "| Departure | 2 |", "| Not encoded | 1 |")
      expect(page).to include("| 6.A | 12 |", "| 6.B | 19 |", "| 6.D | 35 |", "| 6.J | 12 |")
    end

    it "names the ruleset.md row of a departure and links the Choices table (AC-3.1)" do
      row = page[/^\| 6\.B\.2 \|.*$/]
      expect(row).to include("Departure", "[ruleset.md 4.B.2](ruleset.md#choices)")
    end

    it "gives the reason for the case that is not encoded and links the departures list (AC-3.2)" do
      row = page[/^\| 6\.B\.9 \|.*$/]
      expect(row).to include("Not encoded", "A support names a province only", "ruleset.md#departures-from-preferred-results")
    end

    it "names the Szykman row of a paradox case by its position among the rows that share the cell (AC-3.3)" do
      expect(page[/^\| 6\.F\.14 \|.*$/]).to include("[ruleset.md 4.A.2, row 2 of 2](ruleset.md#choices)")
    end

    it "says which phases a case with two fixtures covers (AC-1.5)" do
      expect(page[/^\| 6\.F\.7 \|.*$/]).to include("movement and retreat")
    end

    it "does not restate the Choices table (AC-3.6)" do
      expect(page).not_to include("Option taken")
      expect(page).to include("](ruleset.md#choices)")
    end

    it "is the same bytes every time, with LF line endings" do
      expect(report.render).to eq(described_class.new(**report_paths).render)
      expect(page).not_to include("\r")
      expect(page.encoding).to eq(Encoding::UTF_8)
    end
  end

  describe "writing and checking" do
    it "writes the page, and a second write changes nothing (AC-5.1)" do
      report.write
      first = File.binread(File.join(@dir, "out.md"))
      report.write
      expect(File.binread(File.join(@dir, "out.md"))).to eq(first)
    end

    it "is current after a write, and stale after a fixture changes (AC-2.2)" do
      expect(report.current?).to be(false)
      report.write
      expect(report.current?).to be(true)
      path = File.join(@dir, "datc/6.B.2.yml")
      File.write(path, File.read(path, encoding: "UTF-8").sub("departure: true\n", ""))
      expect(described_class.new(**report_paths).current?).to be(false)
    end

    it "reads and writes only the four paths it was given (AC-5.8)" do
      report.write
      expect(Dir.children(@dir).sort).to eq(%w[datc out.md reference.html ruleset.md])
    end
  end
```

with, in the same file, `let(:report_paths)` giving the four keywords (and `report` built from it). Added in the same phase, `page_spec.rb` holds the checks over the **real** files:

```ruby
# frozen_string_literal: true

require_relative "../../bin/datc_report_tools/report"

RSpec.describe "docs/datc-compliance.md" do
  root = File.expand_path("../..", __dir__)
  let(:page_path) { File.join(root, "docs/datc-compliance.md") }
  let(:report) { DatcReportTools::Report.for(root) }

  it "is exactly what bin/datc_report writes (AC-2.1)" do
    expect(File.read(page_path, encoding: "UTF-8")).to eq(report.render),
      "docs/datc-compliance.md is out of date; run bin/datc_report and commit the result"
  end

  it "has a row for every case of the reference copy, once each, in order (AC-1.1)" do
    ids = File.read(page_path, encoding: "UTF-8").scan(/^\| (6\.[A-J]\.\d+) \|/).flatten
    reference = File.read(File.join(root, "docs/reference/datc-v3.4.html"), encoding: "UTF-8")
                    .scan(/\bid="(6\.[A-J]\.\d+)"/).flatten.uniq
    expect(ids.size).to eq(176)
    expect(ids).to eq(reference.sort_by { |id| DatcReportTools.case_key(id) })
  end
end
```

Then the code, added to `Report` (`require "yaml"` is already there):

```ruby
    # The page. Every string is the gem's own; nothing is copied from the reference copy.
    def render
      <<~MARKDOWN
        # DATC compliance report

        <!-- Generated by bin/datc_report from the fixtures under spec/datc/ and from docs/ruleset.md. Do not edit by hand: run bin/datc_report and commit the result. -->

        This page lists each test case of chapter 6 of the DATC, version 3.4, by its section number, and says where the gem stands on it. It is generated, so it cannot drift from the fixtures: a spec in `bundle exec rspec` fails when this file is out of date. Every encoded case is run by the suite on every run, so a case that fails fails the suite; the page records no separate result.

        A case has one of four statuses:

        - **Preferred:** the gem gives the result the DATC prefers.
        - **Preferred, paradox rule:** the gem gives the preferred result by Szykman's rule, which settles the convoy paradoxes.
        - **Departure:** the gem's result differs from the preferred one, for a reason recorded in `ruleset.md`.
        - **Not encoded:** the case has no fixture, with the reason.

        Where a case rests on a choice, the row names the row of [`ruleset.md`](ruleset.md#choices) that records it, by the text of its DATC section cell. Only the rows whose first column names a case are cited this way; a case that a row mentions only in its reasoning is not.

        ## Summary

        #{summary_table}

        #{sections_table}

        #{section_blocks}
        ## Where the choices are

        - [`ruleset.md`](ruleset.md#choices): every choice the engine makes, keyed by DATC section.
        - [Departures from preferred results](ruleset.md#departures-from-preferred-results).
        - The contract: [DATC scope](interface.md#datc-scope), [for retreats](interface.md#datc-scope-for-retreats) and [for adjustments](interface.md#datc-scope-for-adjustments).
        - The specs that encoded the cases: [005 movement phase](specs/005-movement-phase-interface/spec.md), [014 adjudication](specs/014-adjudicate-movement/spec.md), [015 convoys](specs/015-convoys/spec.md), [036 retreats](specs/036-retreats/spec.md), [037 adjustments](specs/037-adjustments/spec.md), [039 convoy paradoxes](specs/039-convoy-paradoxes/spec.md). [038 next phase](specs/038-next-phase/spec.md) has no DATC cases; its choices are in `ruleset.md`.
        - This report: [040](specs/040-datc-report/spec.md).
      MARKDOWN
    end

    def write
      File.write(@output_path, render, encoding: "UTF-8")
    end

    def current?
      File.file?(@output_path) && File.read(@output_path, encoding: "UTF-8") == render
    end
```

with these private helpers (all plain string building):

```ruby
    def summary_table
      counts = cases.map(&:status).tally
      rows = LABELS.map { |status, label| "| #{label} | #{counts.fetch(status, 0)} |" }
      ["| Status | Cases |", "|---|---|", *rows, "| All | #{cases.size} |"].join("\n")
    end

    def sections_table
      rows = SECTIONS.map do |section, covers|
        "| #{section} | #{cases.count { |kase| kase.id.start_with?("#{section}.") }} | #{covers} |"
      end
      ["| Section | Cases | Covers |", "|---|---|---|", *rows].join("\n")
    end

    def section_blocks
      cases.group_by { |kase| kase.id[0, 3] }.map do |section, list|
        rows = list.map { |kase| "| #{kase.id} | #{LABELS.fetch(kase.status)} | #{cell(kase.description)} | #{cell(notes(kase))} |" }
        ["## #{section}: #{SECTIONS.fetch(section)}", "", "| Case | Status | What it checks | Notes |", "|---|---|---|---|", *rows, ""].join("\n")
      end.join("\n")
    end

    # Notes in the order: the case's own note, the phases when there are two, the ruleset.md rows it cites.
    def notes(kase)
      parts = []
      parts << kase.note if kase.note
      parts << "Fixtures in the #{kase.phases.join(" and ")} phases." if kase.phases.size > 1
      parts << "Rests on #{kase.rows.map { |row| row_link(row) }.join(", ")}." unless kase.rows.empty?
      parts.join(" ")
    end

    def row_link(row)
      label = row.of > 1 ? "#{row.section}, row #{row.nth} of #{row.of}" : row.section
      "[ruleset.md #{label}](ruleset.md#choices)"
    end

    def cell(text) = text.gsub("|", "\\|").gsub(/\s+/, " ").strip
```

`<<~MARKDOWN` strips the common indent, so the interpolated multi-line blocks must not be indented further than the text beside them; they are single interpolations on their own lines, which is safe. For 6.F.7 the phrase "movement and retreat phases" must read "movement and retreat" in the examples; the code above gives "Fixtures in the movement and retreat phases." which contains it.

The wrapper `bin/datc_report` (executable, `chmod +x`):

```ruby
#!/usr/bin/env ruby
# frozen_string_literal: true

# Writes docs/datc-compliance.md from the DATC fixtures and docs/ruleset.md.
#
#   bin/datc_report           rewrite the page
#   bin/datc_report --check   exit 1 when the page is stale; write nothing

require "optparse"
require_relative "datc_report_tools/report"

check = false
parser = OptionParser.new do |opts|
  opts.banner = "Usage: bin/datc_report [--check]"
  opts.on("--check", "Exit 1 when docs/datc-compliance.md is stale; write nothing") { check = true }
end
begin
  args = parser.parse(ARGV)
rescue OptionParser::ParseError => e
  abort "bin/datc_report: #{e.message}\n#{parser}"
end
abort parser.to_s unless args.empty?

begin
  report = DatcReportTools::Report.for(File.expand_path("..", __dir__))
  if check
    exit 0 if report.current?

    warn "bin/datc_report: docs/datc-compliance.md is out of date; run bin/datc_report and commit the result"
    exit 1
  end
  report.write
  puts "Wrote docs/datc-compliance.md"
rescue DatcReportTools::Error => e
  warn "bin/datc_report: #{e.message}"
  exit 1
end
```

One more example in `report_spec.rb` runs the real script (`--check` writes nothing, exits 0 once the page is generated):

```ruby
  describe "bin/datc_report --check" do
    it "exits zero and writes nothing when the page is current (AC-5.2)" do
      script = File.join(root, "bin/datc_report")
      page = File.join(root, "docs/datc-compliance.md")
      before = File.binread(page)
      _out, err, status = Open3.capture3(RbConfig.ruby, script, "--check")
      expect(status.success?).to be(true), err
      expect(File.binread(page)).to eq(before)
    end
  end
```

(`require "open3"` at the top; it runs after the first `bin/datc_report`.) Run `bin/datc_report` once to write the page, read it, and check the 6.B.2, 6.B.9, 6.F.14 and 6.F.7 rows by eye.

**Verify:** `bundle exec rspec spec/datc_report`, `bin/datc_report --check; echo $?` (0), and `bin/datc_report && git status --short` (no change on a second run). **Commit:** "Generate the DATC compliance report from the fixtures (#40)".

## Phase 4: nothing is quoted

**Implements:** FR-4 (the no-quoting check). **Satisfies:** AC-4.1, AC-4.2, AC-4.3, AC-4.4, AC-4.5. **Files:** `spec/datc_report/page_spec.rb`.

Spec first. Add to `page_spec.rb`, below its `# frozen_string_literal: true` line (a require or module placed above the magic comment makes Ruby ignore the comment and warn, and `config.warnings` is on). Keep the `&nbsp;` replacement in `words`: `CGI.unescapeHTML` leaves `&nbsp;` as it is.

```ruby
require "cgi/escape"

# The check of AC-4.1: no run of eight words of any one cell or line of the page appears in the reference copy.
module QuotingCheck
  RUN = 8

  def self.words(text)
    CGI.unescapeHTML(text.gsub("&nbsp;", " ")).downcase.gsub(/[^\p{Alnum}]+/, " ").split
  end

  def self.reference_html(path)
    File.read(path, encoding: "UTF-8").gsub(%r{<(script|style)\b.*?</\1>}mi, " ").gsub(/<[^>]*>/, " ")
  end

  def self.reference_runs(path) = words(reference_html(path)).each_cons(RUN).to_set

  # Each table cell and each other line of prose, one at a time, without link targets or the generated-by comment.
  def self.pieces(page)
    page.each_line.flat_map do |line|
      next [] if line.start_with?("<!--")

      line = line.gsub(/\]\([^)]*\)/, "]")
      line.start_with?("|") ? line.split("|").drop(1) : [line]
    end
  end

  def self.quoted(page, runs)
    pieces(page).select { |piece| words(piece).each_cons(RUN).any? { |run| runs.include?(run) } }
  end
end
```

and, inside the `RSpec.describe`:

```ruby
  describe "no quoting from the DATC" do
    let(:reference_path) { File.join(root, "docs/reference/datc-v3.4.html") }
    let(:runs) { QuotingCheck.reference_runs(reference_path) }

    it "finds no run of eight words of the page's prose in the reference copy (AC-4.1)" do
      expect(QuotingCheck.quoted(File.read(page_path, encoding: "UTF-8"), runs)).to eq([])
    end

    it "would find a sentence of eight or more words taken from the reference copy (AC-4.2)" do
      words = QuotingCheck.words(QuotingCheck.reference_html(reference_path))
      sample = words[200, QuotingCheck::RUN + 2].join(" ")
      expect(QuotingCheck.quoted("| 6.A.1 | Preferred | #{sample} | x |\n", runs)).not_to be_empty
      broken = (words[200, 7] + ["zzqx"] + words[208, 2]).join(" ")
      expect(QuotingCheck.quoted("| 6.A.1 | Preferred | #{broken} | x |\n", runs)).to eq([])
    end

    it "gives no section description equal to the section's heading in the reference copy, number removed (AC-4.5)" do
      html = File.read(reference_path, encoding: "UTF-8")
      headings = html.scan(/<h3 id="(6\.[A-J])"/).flatten
      expect(headings.size).to eq(10)
      headings.each do |section|
        title = html[/<h3 id="#{Regexp.escape(section)}"[^>]*>(.*?)<\/h3>/m, 1].to_s.gsub(/<[^>]*>/, " ")
        expect(QuotingCheck.words(DatcReportTools::Report::SECTIONS.fetch(section)))
          .not_to eq(QuotingCheck.words(title).drop(2)), section
      end
    end
  end
```

(The proof: ten consecutive words of the reference are found, and the same ten with the eighth replaced by a word the reference does not hold are not, since no eight-word run of them is left whole. The slice at 200 is inside the body of the file; the spec asserts both outcomes, so a bad offset fails loudly.)

**Red-first, honestly stated.** The AC-4.1 and AC-4.5 examples pass as soon as they are written, because Phase 3 step 0 has already removed the only two offending summaries; they are guards. The AC-4.2 example is the proof that the check can fail: it feeds the check ten words of the reference and is red until `QuotingCheck` exists. If the AC-4.1 example flags a sentence of the page's own introduction, reword that sentence and regenerate (`bin/datc_report`); the check, not the plan, is the judge.

AC-4.3 and AC-4.4 are review checks: `git diff main -- docs/reference/` is empty, and `grep -rn` of the new files for a distinctive phrase copied from the reference finds nothing (the implementation review does both).

**Verify:** `bundle exec rspec spec/datc_report spec/datc`. **Commit:** "Check that the DATC report quotes nothing (#40)".

## Phase 5: links, records, packaging, the whole suite

**Implements:** FR-4 (link check, packaging check), FR-5. **Satisfies:** AC-5.3, AC-5.4, AC-5.5, AC-5.6, AC-5.7, AC-5.9. **Files:** `spec/datc_report/page_spec.rb`, `spec/release_tools/packaging_spec.rb`, `README.md`, `docs/interface.md`, `AGENTS.md`, `CHANGELOG.md`.

Specs first. The link and packaging examples pass as soon as they are written for the files already there, except the README and `interface.md` link example, which is red until the records below are made; the others are guards. In `page_spec.rb`:

```ruby
  describe "links" do
    # A heading's anchor as GitHub renders it: lower case, punctuation other than hyphens dropped, spaces to hyphens.
    def anchors(path)
      File.read(path, encoding: "UTF-8").scan(/^[#]{1,6} (.+)$/).flatten
          .map { |text| text.downcase.gsub(/[^\p{Alnum}\s-]/, "").gsub(/\s/, "-") }
    end

    it "points every relative link of the page at a file, and a heading that exists (AC-5.7)" do
      page = File.read(page_path, encoding: "UTF-8")
      links = page.scan(/\]\(([^)]+)\)/).flatten.reject { |target| target.start_with?("http") }
      expect(links).not_to be_empty
      links.each do |target|
        file, anchor = target.split("#", 2)
        path = File.expand_path(file, File.dirname(page_path))
        expect(File.file?(path)).to be(true), "#{target}: no such file"
        expect(anchors(path)).to include(anchor), "#{target}: no such heading" if anchor
      end
    end

    it "is linked from the README and from the DATC scope of the interface (AC-5.4)" do
      expect(File.read(File.join(root, "README.md"), encoding: "UTF-8")).to include("docs/datc-compliance.md")
      scope = File.read(File.join(root, "docs/interface.md"), encoding: "UTF-8")[/^### DATC scope\n.*?(?=^## )/m]
      expect(scope).to include("datc-compliance.md")
    end
  end
```

(The anchor example of `interface.md#datc-scope-for-retreats` etc. is covered by the same loop.) In `spec/release_tools/packaging_spec.rb` add:

```ruby
  it "holds neither the DATC report nor its script (AC-5.3)" do
    expect(gemspec.files.grep(/datc_report|datc-compliance/)).to be_empty
  end
```

Then the records:

- `README.md`: after the status paragraph add one sentence: "Where each DATC test case stands is in [docs/datc-compliance.md](docs/datc-compliance.md)." (the README ships in the gem, but the link is to a file in the repository; `docs/interface.md` is linked the same way).
- `docs/interface.md`, "DATC scope": add the sentence "Case by case, with the status of each, the result is in [the DATC compliance report](datc-compliance.md)." after the list of exceptions. In the second paragraph of the file, reword the sentence "Every value object has a hash form, which can be saved as JSON and rebuilt into an equal object later." to: "Every value object except `TA::AdjustmentCount` has a hash form, which can be saved as JSON and rebuilt into an equal object later; `TA::AdjustmentCount` is a query result with no hash form by design (see [Adjustments](#adjustments))." The sentence after it about the map ("The map is the one exception: it is queried, never stored") keeps its wording but "the one exception" becomes "an exception of another kind", so the two exceptions are not confused (AC-5.9). No `CHANGELOG.md` line for it.
- `AGENTS.md`, layout table: two rows, `docs/datc-compliance.md` ("The DATC compliance report, generated from the fixtures by `bin/datc_report`; regenerate it and commit it whenever a fixture or `docs/ruleset.md` changes") and extend the `bin/` row to name `bin/datc_report` and `bin/datc_report_tools/` (development code, never ships).
- `CHANGELOG.md`, "Unreleased / Added": one line: "The DATC compliance report (#40): `docs/datc-compliance.md` lists each chapter 6 case with its status, generated from the fixtures by `bin/datc_report`; a spec fails when the page drifts, and the page quotes nothing from the DATC. No interface change."

**Verify:** `bundle exec rspec` (the whole suite, once, with no other run alongside) and `bin/datc_report --check; echo $?`. Then the final checks by hand: `git diff main --stat` lists only files of the "File structure" table; `git diff main -- docs/reference lib data` is empty; `ls bin`. **Commit:** "Link the DATC report from the README and the interface, and record it (#40)".

## Done-when, mapped to commands

| Done when | Proof |
|---|---|
| Every case of 6.A to 6.J appears with a status that matches the fixtures | `bundle exec rspec spec/datc_report/page_spec.rb` (drift, coverage) and `spec/datc_report/report_spec.rb` (counts, errors on copies) |
| Each departure links its `ruleset.md` row | `report_spec.rb` (AC-3.1, AC-3.3, AC-3.4) and the link check of `page_spec.rb` |
| The page quotes nothing from the DATC | the no-quoting examples of `page_spec.rb`, plus the review checks of AC-4.3 and AC-4.4 |
| What keeps it true runs in `bundle exec rspec` and passes | `bundle exec rspec` from `adjudicator/`: zero failures |
| Nothing outside `adjudicator/`; gemspec list unchanged | `git diff main --stat`; the packaging example |

## Self-review

- **Spec coverage.** FR-1 (render), FR-2 (Phases 2 and 3), FR-3 (the constants of Phase 2 and the marker of Phase 1), FR-4 (Phases 3 to 5), FR-5 (Phases 4 and 5). Every AC is placed: AC-1.x and AC-2.x in Phases 2 and 3, AC-3.x in Phases 1 to 3, AC-4.x in Phase 4, AC-5.1 and AC-5.2 in Phase 3, AC-5.3 to AC-5.9 in Phase 5, AC-5.8 (paths) in the shape of `Report`.
- **Types.** `Report.new` takes `fixtures_dir:`, `ruleset_path:`, `reference_path:`, `output_path:` everywhere; `Report.for(root)`; `#cases`, `#render`, `#write`, `#current?`. `Row(section, question, nth, of)`; `Case(id, status, description, phases, rows, note)`.
- **Risks.** (1) The 8-word check could fire on a sentence of the page's own introduction: Phase 4 would show it, and the sentence is reworded. (2) The anchor rule is GitHub's, written out in the spec; the example checks the headings of the three files the page links. (3) Every `report_spec` example copies about 1.1 MB into a temporary folder (the reference copy dominates); the `--check` example does not. The suite reads about 180 small files and the reference copy several times in Phases 2 to 4 (each example builds its own copy in a temporary folder): expect a few seconds; if the whole addition exceeds two seconds, share one copy per file with `before(:all)` and copy only for the examples that alter a file.
