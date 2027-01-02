require "json"

RSpec.describe "the map, game and piece data" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:map) { Scripts.data(site, "map") }
  let(:game) { Scripts.data(site, "game") }
  let(:pieces) { Scripts.data(site, "pieces") }

  let(:powers) { %w[austria england france germany italy russia turkey] }
  let(:master) { REPO_ROOT.join("assets/map/classic-realistic.svg").read }

  def attribute(tag, name) = tag[/\s#{name}="([^"]*)"/, 1]

  it "is comments and one JSON value in each file" do
    %w[map game pieces].each { |name| expect(Scripts.data(site, name)).to be_a(Hash) }
  end

  describe "the map" do
    it "has the master's 76 areas, in its order" do
      kinds = { "sea" => "s", "land" => "l", "impassable" => "i" }
      areas = master.scan(/<path\s[^>]*data-area="[^>]*>/m).reject { |tag| tag.include?("data-province=") }
      expected = areas.map { |tag| [attribute(tag, "data-area"), kinds.fetch(tag[/map-area--(\w+)/, 1]), attribute(tag, "d")] }
      expect(expected.size).to eq(76)
      expect(map["areas"] == expected).to be(true), "assets/data/map.js is out of date: refresh it (README.md, \"Refreshing a copy\")"
    end

    it "has the master's neutral shape" do
      shape = attribute(master[/<path\s[^>]*class="map-neutral"[^>]*>/m], "d")
      expect(map["neutral"] == shape).to be(true), "assets/data/map.js is out of date: refresh it (README.md, \"Refreshing a copy\")"
    end

    it "has the master's 81 unit positions and no others" do
      anchors = JSON.parse(REPO_ROOT.join("assets/map/classic-realistic.anchors.json").read)["areas"]
      expect(anchors.size).to eq(81)
      expect(map["positions"]).to eq(anchors.transform_values { |a| a["unit"] })
    end
  end

  describe "the pieces" do
    %w[army fleet].each do |kind|
      it "has the master's #{kind}" do
        original = REPO_ROOT.join("assets/icons/#{kind}.svg").read.scan(/ d="([^"]+)"/).flatten
        expect([pieces[kind]["body"], *pieces[kind]["marks"].scan(/ d="([^"]+)"/).flatten]).to eq(original)
      end
    end

    # web/docs/design-system.md names them. They are written here because this side never reads the app's files.
    it "has the app's color for each power" do
      expect(pieces["colors"]).to eq(
        "austria" => "#586f2a", "england" => "#822635", "france" => "#744983", "germany" => "#196666",
        "italy" => "#866713", "russia" => "#994324", "turkey" => "#324e8f"
      )
    end
  end

  # The game was played by AI agents. This keeps it to what the board shows:
  # nobody's name, note or message can come along with a new recording.
  describe "the game" do
    fields = %w[len beats units n k d own c t p y born at ev to a b cut out by via]
    kinds = %w[m r a z move bounce sup conv hold ret die A F]

    def walk(value, keys, texts)
      case value
      when Hash then value.each { |k, v| keys << k; walk(v, keys, texts) }
      when Array then value.each { |v| walk(v, keys, texts) }
      when String then texts << value
      end
    end

    it "holds orders, results and nothing else" do
      keys, texts = [], []
      walk(game, keys, texts)
      places = map["positions"].keys | map["areas"].map(&:first)
      expect(keys.uniq.grep_v(/\A\d+\z/) - places - fields).to eq([])
      expect(texts.uniq - places - powers - kinds).to eq([])
      expect(game["beats"].size).to be > 10
      expect(game["units"].size).to be >= 22
    end
  end
end
