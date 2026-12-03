RSpec.describe "the head and the footer" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:page) { site.page }

  it "is titled with the name alone" do
    expect(page.title).to eq("Trucebearer")
  end

  it "describes the app in the manifest's words" do
    expect(page.meta("description")).to eq(
      "Enter your secret orders on your phone and have each turn adjudicated, around a physical board."
    )
  end

  it "carries the link-preview fields" do
    expect(page.meta("og:title")).to eq("Trucebearer")
    expect(page.meta("og:description")).to eq(page.meta("description"))
    expect(page.meta("og:url")).to eq("https://trucebearer.app/")
    expect(page.meta("og:image")).to eq("https://trucebearer.app/assets/brand/og-image-1200x630.png")
    expect(page.meta("twitter:card")).to eq("summary_large_image")
  end

  it "names its canonical address" do
    expect(page.html).to include('<link rel="canonical" href="https://trucebearer.app/">')
  end

  it "links its icons" do
    expect(page.html).to include('<link rel="icon" href="/icon.svg" type="image/svg+xml">')
    expect(page.html).to include('<link rel="icon" href="/favicon.ico" sizes="32x32">')
    expect(page.html).to include('<link rel="apple-touch-icon" href="/apple-touch-icon.png">')
  end

  it "sets a theme color for each theme" do
    expect(page.html).to match(/<meta name="theme-color" content="#eef3f6" media="\(prefers-color-scheme: light\)">/)
    expect(page.html).to match(/<meta name="theme-color" content="#16191D" media="\(prefers-color-scheme: dark\)">/i)
  end

  it "links the source and names the license in the footer" do
    footer = page.html[/<footer.*<\/footer>/m]
    expect(footer).to include('href="https://github.com/plainprogrammer/trucebearer"')
    expect(footer).to include("CC BY-SA 4.0")
  end

  it "carries the trademark disclaimer" do
    disclaimer = page.html[/<p class="disclaimer">.*?<\/p>/m]
    expect(disclaimer).to include("independent, unofficial companion")
    expect(disclaimer).to include("Diplomacy® is a registered trademark of Hasbro, Inc.")
    expect(disclaimer).to include("not affiliated with, sponsored or endorsed by Hasbro, Avalon Hill or Renegade Game Studios")
    expect(disclaimer).to include("buying a copy")
  end

  {
    "assets/brand/og-image-1200x630.png" => "assets/brand/social/og-image-1200x630.png",
    "icon.svg" => "assets/brand/rails/public/icon.svg",
    "favicon.ico" => "assets/brand/rails/public/favicon.ico",
    "apple-touch-icon.png" => "assets/brand/rails/public/apple-touch-icon.png"
  }.each do |published, master|
    it "publishes #{published} as an exact copy of its master" do
      expect(site.read(published).b).to eq(REPO_ROOT.join(master).binread)
    end
  end
end
