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
