require "digest"

RSpec.describe "the scripts" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:scripts) { site.paths.grep(/\.js\z/) }
  let(:code) { scripts.grep(%r{\Aassets/js/}) }
  let(:pieces) { Scripts.data(site, "pieces") }
  let(:demo) { site.read("assets/css/demo.css") }

  def holding(text) = scripts.select { |path| site.read(path).include?(text) }

  # Markup that a script writes obeys the host's policy too: a style attribute
  # in it is blocked. Setting element.style from a script is allowed.
  it "write no style attribute and no handler into their markup" do
    expect(code).not_to be_empty
    scripts.each do |path|
      js = site.read(path)
      expect(js).not_to match(/style\s*=\s*\\?["']/), "#{path} writes a style attribute"
      expect(js).not_to match(/\bstyle["']?\s*:\s*["'`]/), "#{path} hands a style attribute to an element"
      expect(js).not_to match(/setAttribute(NS)?\([^)]*["']style["']/), "#{path} sets a style attribute"
      expect(js).not_to match(/<[^>]*\son\w+=\\?["']/), "#{path} writes an event handler"
      expect(js).not_to match(/\beval\(|new Function|insertAdjacentHTML\([^)]*<script/), "#{path} runs text as code"
    end
  end

  it "ask nobody for anything" do
    scripts.each do |path|
      expect(site.read(path)).not_to match(/\bfetch\(|XMLHttpRequest|sendBeacon|WebSocket|document\.cookie|localStorage|sessionStorage|\.src\s*=|\bimport\b\s*[("'{*]/), path
    end
  end

  it "keep data out of the files that hold code" do
    code.each { |path| expect(site.read(path).lines.map(&:size).max).to be <= 2_000, path }
  end

  it "hold each shape, drawing and power color once" do
    map = Scripts.data(site, "map")
    elsewhere = (scripts - ["assets/data/map.js"]).map { |path| site.read(path) }
    expect(map["areas"].select { |_, _, shape| elsewhere.any? { |js| js.include?(shape) } }.map(&:first)).to eq([])
    expect(holding(map["neutral"])).to eq(["assets/data/map.js"])
    %w[army fleet].each { |kind| expect(holding(pieces[kind]["body"])).to eq(["assets/data/pieces.js"]) }
    pieces["colors"].each_value { |color| expect(holding(color)).to eq(["assets/data/pieces.js"]) }
  end

  # A visitor's copy has to say what it is under, because the rest of the site is under another license.
  describe "the licenses" do
    def first_lines(path) = site.read(path).lines.first(2).join

    it "are named first in each file, the code's and the data's" do
      (code + ["assets/css/demo.css"]).each do |path|
        expect(first_lines(path)).to match(%r{\A(//|/\*) SPDX-License-Identifier: AGPL-3\.0-or-later( \*/)?\n(//|/\*) \(C\) 2026 James Thompson\. License text: /assets/js/LICENSE\.txt( \*/)?\n\z}), path
      end
      (scripts - code).each do |path|
        expect(first_lines(path)).to start_with("// SPDX-License-Identifier: CC-BY-SA-4.0\n"), path
      end
    end

    it "are named first in the other stylesheets too" do
      sheets = site.paths.grep(/\.css\z/) - ["assets/css/demo.css"]
      expect(sheets.size).to eq(5)
      sheets.each { |path| expect(site.read(path)).to start_with("/* SPDX-License-Identifier: CC-BY-SA-4.0 */\n"), path }
    end

    it "come with the code's whole text" do
      expect(site.read("assets/js/LICENSE.txt") == SITE_ROOT.join("spec/LICENSE").read).to be(true), "assets/js/LICENSE.txt is not the text in spec/LICENSE"
      expect(site.read("assets/js/LICENSE.txt")).to include("GNU AFFERO GENERAL PUBLIC LICENSE")
    end
  end

  # No browser runs here, so these hold the lines that the behavior rests on.
  describe "the home page's own" do
    let(:home) { site.read("assets/js/home.js") }

    it "moves nothing by itself when the reader asks for reduced motion" do
      expect(home).to include("const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;")
      expect(home).to match(/const aim = \(\) => \{\s*if \(calm\) return FROM;/)
      expect(home).to match(/now = calm \? FROM : 0/)
      expect(home).to match(/\bstopped = calm\b/)
      expect(home).to match(/if \(!stopped\) go\(true\)/)
    end

    it "marks the step that is playing" do
      expect(home).to match(/here \? b\.setAttribute\('aria-current', 'step'\) : b\.removeAttribute\('aria-current'\)/)
    end
  end

  describe "the demo" do
    it "has a maker for each of its eleven scenes" do
      scenes = site.read("assets/js/demo-phone.js")[/scenes: (\[\[.*?\]\])/, 1]
      names = JSON.parse(scenes).map(&:first)
      expect(names).to eq(%w[scan power seat move support submit change waiting reveal results board])
      makers = site.read("assets/js/demo-scenes.js").scan(/^(\w+): \(kit, W\) => \{$/).flatten
      expect(makers).to eq(names)
    end

    # The screens are copied by hand, so nothing else notices one that still has
    # the words of an older release (docs/page.md, "The demo").
    it "says what the app's screens say" do
      screens = site.read("assets/js/demo-screens.js")
      ["Already playing this game in another browser or app? Don't join again here.", "unit-row__order--none", "Your turn to order", "then submit. A unit with no order holds.",
       "See the board map", "Saved, not submitted yet", "If you change an order, submit again.", "Orders submitted",
       "Change orders", "Everyone has submitted", "The table is waiting for you", "Review and reveal", "The other powers"].each do |words|
        expect(screens).to include(words)
      end
    end

    it "shows nothing the app no longer says" do
      demo_words = site.read("assets/js/demo-screens.js") + site.read("assets/js/demo-scenes.js")
      ["Keep this page", "Skip to orders", "units ordered.", "Move where?"].each do |words|
        expect(demo_words).not_to include(words)
      end
    end

    # Lists and power tiles have no margin of their own. The app's wrapper around
    # each is what leaves the gap above it.
    it "keeps the app's spacing above lists and power tiles" do
      screens = site.read("assets/js/demo-screens.js")
      expect(screens).to include(%(<div class="stack">' + tiles + '</div>))
      expect(screens).to include(%(<div class="stack"><div class="field">))
      expect(screens).to include("const part = (choices, heading) => '<div>'")
      expect(screens).not_to match(/trail[^\n]*, list\(|', list\(\[/)
    end

    # Its picture is drawn at one size and then scaled. Taking the page's size
    # would let a reader's larger setting push the words out of the phone.
    it "sets its own text size" do
      expect(demo[/^#stage \{.*?\}/m]).to match(/font-size: 18px/)
    end

    it "shows each power in the color of its pieces" do
      pieces["colors"].each { |power, color| expect(demo).to include("--color-power-#{power}: #{color};") }
    end

    it "is published with the license of its five glyphs" do
      text = site.read("assets/js/TABLER-LICENSE.txt")
      expect(text).to start_with("MIT License")
      expect(text).to include("Paweł Kuna")
      expect(Digest::SHA256.hexdigest(text.b)).to eq("b740a1d46122672da62833e97f7e7c8a13fa85cbc7445b584b297cc00dde93db")
    end
  end
end
