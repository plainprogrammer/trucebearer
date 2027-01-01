RSpec.describe "the stylesheets" do
  let(:site) { BuiltSite.for(:filled) }
  let(:base) { site.read("assets/css/base.css") }
  # The demo's picture is drawn at one size and then scaled, so its text stays in pixels.
  let(:reading) { site.paths.grep(%r{\Aassets/css/}).reject { |path| path.end_with?("/demo.css") } }

  def token(name) = base[/#{Regexp.escape(name)}:\s*(#\h{6})/i, 1]

  def luminance(hex)
    hex.delete("#").scan(/../).map { |c| c.hex / 255.0 }
       .map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
       .zip([0.2126, 0.7152, 0.0722]).sum { |c, w| c * w }
  end

  def contrast(a, b)
    hi, lo = [luminance(a), luminance(b)].sort.reverse
    (hi + 0.05) / (lo + 0.05)
  end

  {
    "the headline, a button under Play Now" => %w[white --ink],
    "the description, the effective date" => %w[--pale --ink],
    "the footer" => %w[--quiet --ink],
    "a link in the footer" => %w[--ice --ink],
    "reading text" => %w[--ink --pale],
    "a step of the demo" => %w[--muted --pale],
    "a link in a policy" => %w[--steel --pale],
    "Play Now" => %w[white --tap],
    "Play Now under the pointer" => %w[white --tap-dark],
    "a highlighted word" => %w[--tap white]
  }.each do |what, (front, back)|
    it "keeps #{what} readable: #{front} on #{back}" do
      colors = [front, back].map { |name| name == "white" ? "#ffffff" : token(name) }
      expect(contrast(*colors)).to be >= 4.5
    end
  end

  # The pairs above count only while the pages use them.
  {
    "base.css" => {
      "body" => "background: var(--ink); color: #fff", ".go" => "background: var(--tap); color: #fff", ".go:hover" => "background: var(--tap-dark)",
      "body > footer" => "background: var(--ink); color: var(--quiet)", "body > footer a" => "color: var(--ice)", "body > footer a:focus-visible" => "outline-color: #fff"
    },
    "home.css" => {
      ".hero div .lead" => "color: var(--pale)", ".cue" => "color: var(--ice)", ".slab" => "background: var(--pale); color: var(--ink)",
      ".film" => "background: var(--pale); color: var(--ink)", ".bar button" => "color: var(--muted)", ".also a" => "color: #fff"
    },
    "titled.css" => {
      ".title p" => "color: var(--pale)", "main" => "background: var(--pale); color: var(--ink)", "main a" => "color: var(--steel)", "mark" => "background: #fff; color: var(--tap)"
    }
  }.each do |sheet, rules|
    it "uses those colors in #{sheet}" do
      css = site.read("assets/css/#{sheet}")
      rules.each do |selector, wanted|
        rule = css[/^#{Regexp.escape(selector)} \{(.*?)\}/, 1].to_s.split(";").map(&:strip)
        expect(rule).to include(*wanted.split("; ")), "#{selector} in #{sheet} should have #{wanted}"
      end
    end
  end

  it "sizes text in rem and sets no root size" do
    reading.each do |path|
      css = site.read(path)
      expect(css).not_to match(/font(-size)?:[^;}]*\dpx/), "#{path} has a text size in pixels"
      expect(css).not_to match(/(^|\})[^{}]*(\bhtml|:root)\b[^{}]*\{[^}]*font(-size)?:/m), "#{path} sets a root size"
    end
  end

  # The demo's app screens set no font for their headings, so a bare rule here would change them.
  it "styles no bare heading or text element for every page" do
    selectors = base.gsub(%r{/\*.*?\*/}m, "").scan(/([^{}]+)\{/).flatten.flat_map { |list| list.split(",") }.map(&:strip)
    expect(selectors).to include(":root", "body")
    expect(selectors & %w[h1 h2 h3 p ul ol li section]).to eq([])
  end

  it "serves Fraunces from the site, with a fallback while it loads" do
    face = base[/@font-face\s*\{.*?\}/m]
    expect(face).to include('url("/assets/fonts/Fraunces.woff2")')
    expect(face).to match(/font-display:\s*swap/)
    expect(base).to match(/--display:\s*Fraunces, Georgia, serif/)
  end

  it "links the shared stylesheet from every page" do
    site.paths.grep(/\.html\z/).each do |path|
      expect(site.read(path)).to include('<link rel="stylesheet" href="/assets/css/base.css">')
    end
  end

  it "gives a button under Play Now room, an edge and a focus ring" do
    home = site.read("assets/css/home.css")
    button = home[/^\.also a \{.*?\}/m]
    expect(button).to match(/min-height: 2\.75rem/)
    expect(button).to match(/border: 2px solid var\(--ice\)/)
    expect(button).to match(/color: #fff/)
    expect(button).to match(/font: 600 1\.125rem/)
    expect(home).to match(/\.also a:focus-visible[^{]*\{ outline-color: #fff \}/)
  end
end
