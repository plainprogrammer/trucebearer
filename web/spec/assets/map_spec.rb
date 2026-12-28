require "spec_helper"

# The board map is drawn from copies of the base map and its anchors (docs/architecture.md, "Reference map").
RSpec.describe "The copied map" do
  web = File.expand_path("../..", __dir__)
  masters = File.expand_path("../assets/map", web)
  copies = File.join(web, "app/assets/images/map")
  files = %w[classic-realistic.anchors.json classic-realistic.svg]

  files.each do |name|
    it "keeps #{name} identical to its master" do
      expect(File.binread(File.join(copies, name))).to eq(File.binread(File.join(masters, name)))
    end
  end

  it "holds the two copies and no other file" do
    expect(Dir.children(copies).sort).to eq(files)
  end

  it "never reads the root map folder at run time" do
    sources = Dir.glob(File.join(web, "{app,lib,config}/**/*")).select { |f| File.file?(f) && File.extname(f) != ".woff2" }
    hits = sources.select { |f| File.binread(f).force_encoding("UTF-8").scrub.include?("assets/map") }
    expect(hits).to be_empty, hits.join(", ")
  end
end
