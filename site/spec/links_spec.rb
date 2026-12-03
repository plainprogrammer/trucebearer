require "yaml"

RSpec.describe "the links" do
  def links(name) = BuiltSite.for(name).page.links
  def headings(name) = BuiltSite.for(name).page.headings

  it "has one headline and the description" do
    page = BuiltSite.for(:shipped).page
    expect(page.headings.first).to eq("Gather round the table.")
    expect(page.html.scan(/<h1/).size).to eq(1)
    expect(page.html).to match(%r{<p class="description">\s*A companion for the board game Diplomacy, played face to face\. Everyone enters secret orders on their own phone, and Trucebearer works out the turn\.\s*</p>})
  end

  context "with the shipped data" do
    it "offers Play, and nothing that is not ready" do
      expect(links(:shipped)).to include(["https://play.trucebearer.app", "Play"])
      expect(links(:shipped).map(&:last)).not_to include("Read the guide")
      expect(headings(:shipped)).to eq(["Gather round the table."])
      html = BuiltSite.for(:shipped).page.html
      expect(html).not_to include("<section")
      expect(html).not_to include("<hr")
      expect(html).not_to include("free and open source")
    end

    it "links out only to the app and the source" do
      outside = links(:shipped).map(&:first).reject { |href| href.start_with?("/") }
      expect(outside.uniq).to contain_exactly("https://play.trucebearer.app", "https://github.com/plainprogrammer/trucebearer")
    end
  end

  context "with everything filled in" do
    it "shows every link with its address" do
      expect(links(:filled)).to include(
        ["https://play.example.org", "Play"],
        ["https://guide.example.org", "Read the guide"],
        ["https://apps.apple.com/app/id0000000000", "Download on the App Store"],
        ["https://play.google.com/store/apps/details?id=app.trucebearer.example", "Get it on Google Play"],
        ["https://github.com/sponsors/example", "Sponsor on GitHub"],
        ["https://example.org/give", "Give once"]
      )
      expect(headings(:filled)).to eq(["Gather round the table.", "Get the app", "Support the project"])
      expect(BuiltSite.for(:filled).page.html).to match(%r{<p>\s*Trucebearer is free and open source\.\s*</p>})
      expect(BuiltSite.for(:filled).page.html[/<footer.*<\/footer>/m]).to include('href="https://example.org/source"')
      expect(links(:filled).map(&:first)).not_to include("https://play.trucebearer.app", "https://github.com/plainprogrammer/trucebearer")
    end

    it "makes Play the primary button and the guide the secondary" do
      html = BuiltSite.for(:filled).page.html
      expect(html).to include('<a class="button primary" href="https://play.example.org">Play</a>')
      expect(html).to include('<a class="button secondary" href="https://guide.example.org">Read the guide</a>')
    end
  end

  context "with some entries blank, spaces or half-written" do
    it "shows only the whole ones" do
      texts = links(:partial).map(&:last)
      expect(texts).to include("Download on the App Store", "Give once")
      expect(texts).not_to include("Read the guide", "Get it on Google Play", "No address")
      expect(links(:partial).map(&:first)).not_to include("https://example.org/no-name")
    end
  end

  context "with every optional entry empty, spaces or half-written" do
    it "renders the same page as the shipped data" do
      expect(BuiltSite.for(:blankish).read("index.html")).to eq(BuiltSite.for(:shipped).read("index.html"))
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
      expect(html[/<footer.*<\/footer>/m]).to include('href="https://example.org/source?x=1&amp;y=&quot;2&quot;"')
    end
  end

  it "ships only whole https addresses" do
    data = YAML.load_file(SITE_ROOT.join("_data/links.yml"))
    addresses = [data["play"], data["guide"], data["source"], *data["stores"].to_h.values, *Array(data["supporters"]).compact.map { |s| s["url"] }]
    expect(addresses.compact.reject { |a| a.strip.empty? }).to all(match(%r{\Ahttps://\S+\z}))
    expect(data["play"]).to eq("https://play.trucebearer.app")
  end
end
