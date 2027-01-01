require "zlib"

RSpec.describe "the home page" do
  let(:page) { BuiltSite.for(:shipped).page }

  it "has its headings in order" do
    expect(page.headings).to eq([
      "Gather round the table.",
      "Give your orders in secret.",
      "Find out together.",
      "Join a game and take a turn",
      "Your seat is waiting."
    ])
    expect(page.html.scan(/<h1/).size).to eq(1)
  end

  it "says what Trucebearer is under the headline" do
    expect(page.html).to match(%r{<p class="lead">\s*A companion for the board game Diplomacy, played face to face\. Everyone enters secret orders on their own phone, and Trucebearer works out the turn\.\s*</p>})
  end

  it "shows the logo without linking to itself" do
    expect(page.html).to match(%r{<div class="brand"><img src="/assets/brand/mark-tile\.svg" alt=""><img src="/assets/brand/wordmark-on-dark\.svg" alt="Trucebearer"></div>})
  end

  # The demo draws the app's real buttons. They do nothing here, so a keyboard must not stop on them.
  it "keeps the keyboard out of the demo's picture" do
    expect(page.html).to match(%r{<div id="screen" role="img" aria-label="Demo: [^"]+"><div id="stage" inert></div></div>})
  end

  it "loads its scripts in order, each after the page is read" do
    tags = page.html.scan(/<script\b[^>]*>/)
    names = %w[data/map data/game data/pieces js/map js/demo-phone js/demo-screens js/demo-scenes js/home]
    expect(tags).to eq(names.map { |name| %(<script src="/assets/#{name}.js" defer>) })
  end

  it "is the only page with scripts" do
    site = BuiltSite.for(:shipped)
    (site.paths.grep(/\.html\z/) - ["index.html"]).each { |path| expect(site.read(path)).not_to include("<script") }
  end

  # A first visit: everything but the icons, text packed as a host packs it.
  it "stays light enough for a phone" do
    site = BuiltSite.for(:shipped)
    used = ["index.html", *page.html.scan(%r{<(?:script|img)[^>]* src="/([^"]*)"}).flatten, *page.html.scan(%r{<link rel="stylesheet" href="/([^"]*)"}).flatten,
            *site.paths.grep(/\.woff2\z/)].uniq - ["assets/css/noscript.css"]
    bytes = used.sum { |path| path.end_with?(".woff2") ? site.read(path).bytesize : Zlib.gzip(site.read(path), level: 9).bytesize }
    expect(bytes).to be <= 120_792
  end

  describe "without JavaScript" do
    let(:head) { page.html[%r{<head>.*</head>}m] }
    let(:body) { page.html[%r{<body>.*</body>}m] }

    it "tells the demo in words" do
      expect(body[%r{<noscript>(.*?)</noscript>}m, 1].gsub(/<[^>]*>/, "").strip).to eq(
        "A player scans the host’s code, picks France, orders two armies and a fleet, submits, sees the results after the host reveals, and moves the pieces on the board."
      )
    end

    it "loads its own rules after every other stylesheet, so that they win" do
      sheets = head.scan(/<link rel="stylesheet" href="([^"]*)">/).flatten
      expect(sheets.last).to eq("/assets/css/noscript.css")
      expect(sheets.count("/assets/css/noscript.css")).to eq(1)
      expect(head).to match(%r{<noscript><link rel="stylesheet" href="/assets/css/noscript\.css"></noscript>})
    end

    it "hides what only a script can work, and shortens the empty stretches" do
      css = BuiltSite.for(:shipped).read("assets/css/noscript.css")
      expect(css).to match(/#screen, #say, #bar \{ display: none \}/)
      expect(css).to match(/\.cue \{ visibility: hidden \}/)
      expect(css).to match(/\.beat \{ min-height: 70vh \}/)
      expect(css).to match(/\.last \{ min-height: 100vh \}/)
    end
  end

  it "hides \"Scroll to move the pieces\" when nothing will move" do
    css = BuiltSite.for(:shipped).read("assets/css/home.css")
    expect(css).to match(/@media \(prefers-reduced-motion: reduce\) \{\s*\.cue \{ visibility: hidden \}\s*\}/)
  end
end
