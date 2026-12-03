RSpec.describe "the artwork" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:html) { site.read("index.html") }
  let(:table) { html[/<svg class="table".*?<\/svg>/m] }

  let(:powers) { %w[england france germany italy austria russia turkey] }

  it "shows the mark and a wordmark for each theme" do
    expect(html).to include('src="/assets/brand/mark-tile.svg"')
    expect(html).to match(/<source media="\(prefers-color-scheme: dark\)" srcset="\/assets\/brand\/wordmark-on-dark\.svg">/)
    expect(html).to match(/<img[^>]*src="\/assets\/brand\/wordmark\.svg"[^>]*alt="Trucebearer"/)
  end

  it "gathers four armies and three fleets around one supply center" do
    uses = table.scan(/<use[^>]*>/)
    expect(uses.grep(/href="#piece-army"/).size).to eq(4)
    expect(uses.grep(/href="#piece-fleet"/).size).to eq(3)
    expect(uses.grep(/href="#piece-supply-center"/).size).to eq(1)
  end

  it "gives each power one piece, clockwise from the top, alternating army and fleet" do
    pieces = table.scan(/<use[^>]*class="piece power-(\w+)"[^>]*>/).flatten
    expect(pieces).to eq(powers)
    kinds = table.scan(/<use[^>]*href="#piece-(army|fleet)"[^>]*>/).flatten
    expect(kinds).to eq(%w[army fleet army fleet army fleet army])
  end

  it "is one labeled image for screen readers" do
    expect(table).to match(/<svg class="table"[^>]*role="img"[^>]*aria-label="[^"]+"/)
  end

  {
    "piece-army" => "assets/icons/army.svg",
    "piece-fleet" => "assets/icons/fleet.svg",
    "piece-supply-center" => "assets/icons/supply-center.svg"
  }.each do |id, master|
    it "draws ##{id} with its master's path data" do
      symbol = table[/<symbol id="#{id}".*?<\/symbol>/m]
      original = REPO_ROOT.join(master).read
      expect(symbol.scan(/ d="([^"]+)"/)).to eq(original.scan(/ d="([^"]+)"/))
      expect(symbol.scan(/ (fill|fill-rule)="([^"]+)"/)).to eq(original.scan(/ (fill|fill-rule)="([^"]+)"/))
    end
  end

  %w[mark-tile.svg wordmark.svg wordmark-on-dark.svg].each do |name|
    it "publishes #{name} as an exact copy of its master" do
      expect(site.read("assets/brand/#{name}").b).to eq(REPO_ROOT.join("assets/brand/masters", name).binread)
    end
  end
end
