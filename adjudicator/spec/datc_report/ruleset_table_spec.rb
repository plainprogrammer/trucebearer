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
      expect(described_class.cases_named("Our own contract choice (next phase)")).to eq([])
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
