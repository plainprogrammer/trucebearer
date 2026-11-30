require "spec_helper"
require "digest"
require "nokogiri"

# Spec 082 Story 1: the glyph files are unchanged copies of one pinned Tabler release, with its license and a record of each file's source.
RSpec.describe "The glyph files (spec 082 Story 1)" do
  folder = File.expand_path("../../app/assets/images/glyphs", __dir__)
  svgs = %w[check arrow-bounce scissors door-exit circle-check circle-dashed user-off info-circle alert-triangle
            alert-octagon arrow-left chevron-right crown history].map { |name| "#{name}.svg" }
  source_path = File.join(folder, "SOURCE.txt")
  source = File.exist?(source_path) ? File.read(source_path) : ""
  # Each record line: the SHA-256, the path in the Tabler repository, and the file here, separated by two spaces.
  records = source.lines.filter_map { |line| line.chomp.split("  ", 3) if line.match?(/\A\h{64}  /) }

  it "holds the fourteen files, LICENSE and SOURCE.txt, and nothing else (AC-1.1)" do
    expect(Dir.exist?(folder)).to be(true)
    expect(Dir.children(folder).sort).to eq((svgs + %w[LICENSE SOURCE.txt]).sort)
  end

  it "names the repository, the tag and the commit, and one record for each file and LICENSE (AC-1.2)" do
    expect(source).to include("https://github.com/tabler/tabler-icons", "v3.53.0", "999041dfbde45ad28e6da8af9d96b492461ffb59")
    expect(records.map(&:last).sort).to eq((svgs + %w[LICENSE]).sort)
    records.each do |_sha, path, file|
      expect(path).to eq(file == "LICENSE" ? "LICENSE" : "icons/outline/#{file}")
    end
  end

  it "keeps every file equal to its recorded SHA-256 (AC-1.3)" do
    expect(records).not_to be_empty
    records.each do |sha, _path, file|
      expect(Digest::SHA256.file(File.join(folder, file)).hexdigest).to eq(sha), "#{file} differs from its record"
    end
  end

  it "ships Tabler's MIT license (AC-1.4)" do
    license = File.read(File.join(folder, "LICENSE"))
    expect(license).to include("MIT License", "Copyright (c) 2020-2026 Paweł Kuna", "Permission is hereby granted")
  end

  svgs.each do |file|
    it "keeps #{file} a plain stroked drawing: currentColor, no fill, 24 by 24, nothing active (AC-1.5)" do
      doc = Nokogiri::XML(File.read(File.join(folder, file)))
      root = doc.root
      expect(root.name).to eq("svg")
      expect([ root["stroke"], root["fill"], root["viewBox"] ]).to eq([ "currentColor", "none", "0 0 24 24" ])
      expect(doc.xpath("//*[local-name()='script']")).to be_empty
      expect(doc.xpath("//@*").map(&:name) & %w[href style id]).to be_empty
    end
  end
end
