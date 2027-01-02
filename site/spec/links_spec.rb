require "yaml"

RSpec.describe "the links" do
  def links(name) = BuiltSite.for(name).page.links
  def closing(name) = Page.new(BuiltSite.for(name).page.html[%r{<section class="last">.*?</section>}m]).links

  context "with the shipped data" do
    it "offers Play Now and the guide, and nothing that is not ready" do
      expect(closing(:shipped)).to eq([["https://play.trucebearer.app", "Play Now"], ["https://guide.trucebearer.app", "Read the guide"]])
    end

    it "links out only to the app, the guide and the source" do
      outside = links(:shipped).map(&:first).reject { |href| href.start_with?("/") }
      expect(outside.uniq).to contain_exactly("https://play.trucebearer.app", "https://guide.trucebearer.app", "https://github.com/plainprogrammer/trucebearer")
    end
  end

  context "with everything filled in" do
    it "shows every link after Play Now, in order" do
      expect(closing(:filled)).to eq([
        ["https://play.example.org", "Play Now"],
        ["https://guide.example.org", "Read the guide"],
        ["https://apps.apple.com/app/id0000000000", "Download on the App Store"],
        ["https://play.google.com/store/apps/details?id=app.trucebearer.example", "Get it on Google Play"],
        ["https://github.com/sponsors/example", "Sponsor on GitHub"],
        ["https://example.org/give", "Give once"]
      ])
    end

    it "adds no heading and no sentence for them" do
      expect(BuiltSite.for(:filled).page.headings).to eq(BuiltSite.for(:shipped).page.headings)
      expect(BuiltSite.for(:filled).page.html).not_to match(/Get the app|Support the project|free and open source/)
    end

    it "takes every address from the data" do
      site = BuiltSite.for(:filled)
      expect(site.page.html[%r{<footer.*</footer>}m]).to include('href="https://example.org/source"')
      site.paths.grep(/\.html\z/).each do |path|
        expect(site.page(path).links.map(&:first).join(" ")).not_to match(/play\.trucebearer\.app|plainprogrammer|thomps/), path
      end
    end
  end

  it "writes no address outside the data file" do
    sources = Dir.glob(%w[*.html _layouts/*.html _includes/*.html], base: SITE_ROOT.to_s)
    expect(sources.size).to be >= 5
    sources.each do |path|
      expect(SITE_ROOT.join(path).read).not_to match(/href="https?:|mailto:(?!\{\{)/), "#{path} has an address of its own"
    end
  end

  context "with some entries blank, spaces or half-written" do
    it "shows only the whole ones" do
      expect(closing(:partial).map(&:last)).to eq(["Play Now", "Download on the App Store", "Give once"])
    end
  end

  context "with every optional entry empty, spaces or half-written" do
    it "renders the same page as with every optional entry blank" do
      expect(closing(:blankish)).to eq([["https://play.trucebearer.app", "Play Now"]])
      expect(BuiltSite.for(:blankish).read("index.html")).to eq(BuiltSite.for(:blank).read("index.html"))
      expect(BuiltSite.for(:blankish).read("index.html")).not_to include('class="also"')
    end
  end

  context "with words and addresses that need escaping" do
    let(:html) { BuiltSite.for(:awkward).page.html }

    it "escapes a label and an address where they are written" do
      expect(html).to include('href="https://example.org/give?a=1&amp;b=2"')
      expect(html).to include("Ko-fi &amp; Patreon &lt;3 &quot;friends&quot;")
      expect(html).not_to include("<3")
    end

    it "escapes an address that holds a quote" do
      expect(html).to include('href="https://play.example.org/?a=1&amp;b=&quot;2&quot;"')
      expect(html[%r{<footer.*</footer>}m]).to include('href="https://example.org/source?x=1&amp;y=&quot;2&quot;"')
    end
  end

  it "ships only whole addresses" do
    data = YAML.load_file(SITE_ROOT.join("_data/links.yml"))
    addresses = [data["play"], data["guide"], data["source"], *data["stores"].to_h.values, *Array(data["supporters"]).compact.map { |s| s["url"] }]
    expect(addresses.compact.reject { |a| a.strip.empty? }).to all(match(%r{\Ahttps://\S+\z}))
    expect(data["play"]).to eq("https://play.trucebearer.app")
    expect(data["guide"]).to eq("https://guide.trucebearer.app")
    expect(data["contact"]).to match(/\A[^@\s]+@[^@\s]+\.\w+\z/)
  end
end
