require "spec_helper"
require "tmpdir"
require_relative "../support/brand_icons"

# Spec 052 Story 2 (D7): web/public holds the brand package's icons, byte for byte, and no other image file.
RSpec.describe "The brand icons (spec 052 Story 2)" do
  web = File.expand_path("../..", __dir__)
  masters = File.expand_path("../assets/brand/rails/public", web)
  copies = File.join(web, "public")
  names = BrandIcons::NAMES

  # The names in the list whose bytes differ between two folders, or that are missing from either (AC-2.6).
  differing = lambda do |from, to, list|
    list.reject do |name|
      a = File.join(from, name)
      b = File.join(to, name)
      File.file?(a) && File.file?(b) && File.binread(a) == File.binread(b)
    end
  end

  it "can see the brand package (the whole repository is checked out locally and in CI) (AC-2.3)" do
    expect(Dir.exist?(masters)).to be(true)
    expect(names.select { |name| File.file?(File.join(masters, name)) }).to eq(names)
  end

  names.each do |name|
    it "keeps #{name} identical to the brand package's (AC-2.1)" do
      expect(differing.call(masters, copies, [ name ])).to eq([])
    end
  end

  it "has no other image file directly in public/ (AC-2.2)" do
    images = Dir.children(copies).select { |file| File.file?(File.join(copies, file)) && file.match?(/\.(png|svg|ico)\z/i) }
    expect(images.sort).to eq(names.sort)
  end

  it "never reads the brand folder at run time (AC-2.4)" do
    files = Dir.glob(File.join(web, "{app,lib,config}/**/*")).select { |f| File.file?(f) && File.extname(f) != ".woff2" }
    hits = files.select { |f| File.binread(f).force_encoding("UTF-8").scrub.include?("assets/brand") }
    expect(hits).to be_empty, hits.join(", ")
  end

  it "has the sizes the head and the manifest rely on (the apple-touch icon is 180 by 180)" do
    expect(BrandIcons.png_size(File.join(copies, "apple-touch-icon.png"))).to eq("180x180")
    expect(BrandIcons.png_size(File.join(copies, "icon.png"))).to eq("512x512")
  end

  it "reports a name whose bytes differ and no other (AC-2.6)" do
    Dir.mktmpdir do |one|
      Dir.mktmpdir do |two|
        %w[a.png b.png].each do |name|
          File.binwrite(File.join(one, name), "bytes".b)
          File.binwrite(File.join(two, name), "bytes".b)
        end
        File.binwrite(File.join(two, "b.png"), "bytez".b)

        expect(differing.call(one, two, %w[a.png b.png])).to eq([ "b.png" ])
        expect(differing.call(one, two, %w[a.png c.png])).to eq([ "c.png" ])
      end
    end
  end
end
