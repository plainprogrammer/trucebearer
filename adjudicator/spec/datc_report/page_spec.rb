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
