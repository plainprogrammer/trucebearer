require "digest"

RSpec.describe "the head and the footer" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:page) { site.page }
  let(:pages) { site.paths.grep(/\.html\z/) }

  it "titles the home page with the name alone" do
    expect(page.title).to eq("Trucebearer")
  end

  it "describes the app in the manifest's words" do
    expect(page.meta("description")).to eq(
      "Enter your secret orders on your phone and have each turn adjudicated, around a physical board."
    )
  end

  it "gives every page its link-preview fields, its icons and one theme color" do
    pages.each do |path|
      head = site.page(path)
      expect(head.meta("description")).to match(/\S/), path
      expect(head.meta("og:title")).to eq(head.title)
      expect(head.meta("og:description")).to eq(head.meta("description"))
      expect(head.meta("og:image")).to eq("https://trucebearer.app/assets/brand/og-image-1200x630.png")
      expect(head.meta("twitter:card")).to eq("summary_large_image")
      expect(head.html).to include('<link rel="icon" href="/icon.svg" type="image/svg+xml">')
      expect(head.html).to include('<link rel="icon" href="/favicon.ico" sizes="32x32">')
      expect(head.html).to include('<link rel="apple-touch-icon" href="/apple-touch-icon.png">')
      expect(head.html.scan(/<meta name="theme-color"[^>]*>/)).to eq(['<meta name="theme-color" content="#22262b">'])
    end
  end

  it "names the home page's canonical address" do
    expect(page.html).to include('<link rel="canonical" href="https://trucebearer.app/">')
    expect(page.meta("og:url")).to eq("https://trucebearer.app/")
  end

  it "links the source and both policies in the footer of every page, and names the license" do
    pages.each do |path|
      footer = Page.new(site.read(path)[%r{<footer.*</footer>}m])
      expect(footer.links).to eq([
        ["https://github.com/plainprogrammer/trucebearer", "Source code"],
        ["/privacy.html", "Privacy policy"],
        ["/terms.html", "Terms of service"]
      ]), path
      expect(footer.html).to include("Text and artwork: CC BY-SA 4.0.")
    end
  end

  it "marks no footer link as the current page on the home page" do
    expect(page.html).not_to include("aria-current")
  end

  it "carries the trademark disclaimer on every page" do
    pages.each do |path|
      disclaimer = site.read(path)[%r{<p class="disclaimer">.*?</p>}m]
      expect(disclaimer).to include("independent, unofficial companion")
      expect(disclaimer).to include("Diplomacy® is a registered trademark of Hasbro, Inc.")
      expect(disclaimer).to include("not affiliated with, sponsored or endorsed by Hasbro, Avalon Hill or Renegade Game Studios")
      expect(disclaimer).to include("buying a copy")
    end
  end

  {
    "assets/brand/mark-tile.svg" => "assets/brand/masters/mark-tile.svg",
    "assets/brand/wordmark-on-dark.svg" => "assets/brand/masters/wordmark-on-dark.svg",
    "assets/brand/og-image-1200x630.png" => "assets/brand/social/og-image-1200x630.png",
    "icon.svg" => "assets/brand/rails/public/icon.svg",
    "favicon.ico" => "assets/brand/rails/public/favicon.ico",
    "apple-touch-icon.png" => "assets/brand/rails/public/apple-touch-icon.png"
  }.each do |published, master|
    it "publishes #{published} as an exact copy of its master" do
      expect(site.read(published).b).to eq(REPO_ROOT.join(master).binread)
    end
  end

  # README.md, "The fonts", names the release each file came from.
  {
    "assets/fonts/Fraunces.woff2" => "7a88bdd86e8ed921c7a981bd12870f9befc01d49a9d7ae5b6bba6e22cef4aecf",
    "assets/fonts/OFL.txt" => "bdf4c22802eaf804f998195871c6b8938aac2ac14b2d78a8bd66a6f1eced833b",
    "assets/fonts/IBMPlexMono-Medium-Latin1.woff2" => "41201b658a328b9d00368215c2f1102770f80b15952ab82631e4006255e6365d",
    "assets/fonts/OFL-IBM-Plex-Mono.txt" => "91c25c350d3cac39da2736d74f7ba37ef648f5237a4e330a240615bc8d8c4360"
  }.each do |path, sum|
    it "publishes #{path} unchanged" do
      expect(Digest::SHA256.hexdigest(site.read(path).b)).to eq(sum)
    end
  end
end
