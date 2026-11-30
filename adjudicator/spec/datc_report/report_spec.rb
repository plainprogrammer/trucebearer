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

  it "fails when a case with a hand-written note is no longer a preferred case" do
    path = File.join(@dir, "datc/6.F.19.yml")
    File.write(path, File.read(path, encoding: "UTF-8").sub(/^summary:/, "paradox: true\nsummary:"))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.F\.19.*note.*preferred/)
  end

  it "fails when a case with a departure row of the report's table is no longer a departure" do
    path = File.join(@dir, "datc/6.B.2.yml")
    File.write(path, File.read(path, encoding: "UTF-8").sub("departure: true\n", ""))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.B\.2.*departure row.*not a departure/)
  end

  it "fails with a message, not a backtrace, on an empty fixture, a fixture with no summary, or bad YAML" do
    path = File.join(@dir, "datc/6.A.1.yml")
    File.write(path, "")
    expect { report.cases }.to raise_error(DatcReportTools::Error, /6\.A\.1\.yml.*not a mapping/)
    File.write(path, "case: \"6.A.1\"\n")
    expect { described_class.new(**report_paths).cases }.to raise_error(DatcReportTools::Error, /6\.A\.1\.yml.*no summary/)
    File.write(path, "case: [unclosed\n")
    expect { described_class.new(**report_paths).cases }.to raise_error(DatcReportTools::Error, /6\.A\.1\.yml.*not valid YAML/)
  end

  it "fails with a message when the reference copy can't be read" do
    File.delete(File.join(@dir, "reference.html"))
    expect { report.cases }.to raise_error(DatcReportTools::Error, /reference copy.*needed/)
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
      path = File.join(@dir, "datc/6.A.1.yml")
      File.write(path, File.read(path, encoding: "UTF-8").sub(/^summary:.*$/, "summary: a changed description"))
      expect(described_class.new(**report_paths).current?).to be(false)
    end

    it "is stale after a fixture's flag changes (AC-2.2)" do
      report.write
      path = File.join(@dir, "datc/6.A.1.yml")
      File.write(path, File.read(path, encoding: "UTF-8").sub(/^summary:/, "paradox: true\nsummary:"))
      expect(described_class.new(**report_paths).current?).to be(false)
    end

    it "reads and writes only the four paths it was given (AC-5.8)" do
      repository_page = File.join(root, "docs/datc-compliance.md")
      before = File.binread(repository_page)
      report.write
      expect(Dir.children(@dir).sort).to eq(%w[datc out.md reference.html ruleset.md])
      expect(File.binread(repository_page)).to eq(before)
    end
  end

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
end
