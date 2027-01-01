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
      expect(js).not_to match(/setAttribute(NS)?\([^)]*["']style["']/), "#{path} sets a style attribute"
      expect(js).not_to match(/<[^>]*\son\w+=\\?["']/), "#{path} writes an event handler"
      expect(js).not_to match(/\beval\(|new Function|insertAdjacentHTML\([^)]*<script/), "#{path} runs text as code"
    end
  end

  it "ask nobody for anything" do
    scripts.each do |path|
      expect(site.read(path)).not_to match(/\bfetch\(|XMLHttpRequest|sendBeacon|WebSocket|document\.cookie|localStorage|sessionStorage/), path
    end
  end

  it "keep data out of the files that hold code" do
    code.each { |path| expect(site.read(path).lines.map(&:size).max).to be <= 2_000, path }
  end

  it "hold each shape, drawing and power color once" do
    map = Scripts.data(site, "map")
    expect(holding(map["areas"].first.last)).to eq(["assets/data/map.js"])
    expect(holding(map["neutral"])).to eq(["assets/data/map.js"])
    %w[army fleet].each { |kind| expect(holding(pieces[kind]["body"])).to eq(["assets/data/pieces.js"]) }
    pieces["colors"].each_value { |color| expect(holding(color)).to eq(["assets/data/pieces.js"]) }
  end

  describe "the demo" do
    it "has a maker for each of its eleven scenes" do
      scenes = site.read("assets/js/demo-phone.js")[/scenes: (\[\[.*?\]\])/, 1]
      names = JSON.parse(scenes).map(&:first)
      expect(names).to eq(%w[scan power seat move support submit change waiting reveal results board])
      makers = site.read("assets/js/demo-scenes.js").scan(/^(\w+): \(kit, W\) => \{$/).flatten
      expect(makers).to eq(names)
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
