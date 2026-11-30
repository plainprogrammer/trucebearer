# frozen_string_literal: true

require "cgi/escape"
require_relative "../../bin/datc_report_tools/report"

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

  describe "links" do
    # A heading's anchor as GitHub renders it: lower case, punctuation other than hyphens dropped, spaces to hyphens.
    def anchors(path)
      fenced = false
      headings = File.read(path, encoding: "UTF-8").each_line.filter_map do |line|
        fenced = !fenced if line.start_with?("```")
        line[/\A[#]{1,6} (.+)$/, 1] unless fenced
      end
      headings.map { |text| text.downcase.gsub(/[^\p{Alnum}\s-]/, "").gsub(/\s/, "-") }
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
end
