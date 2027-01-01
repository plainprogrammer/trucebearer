require "rails_helper"
require_relative "../support/rules_helpers"

# The board map's drawing (docs/architecture.md, "Reference map"). The geometry is in the map's own units: 1000 wide.
RSpec.describe BoardMap do
  include RulesHelpers

  let(:position) do
    rules_position(units: [ [ "france", "army", "par" ], [ "russia", "fleet", "stp", "nc" ], [ "england", "fleet", "lon" ] ],
                   ownership: { "par" => "france", "lon" => "england" })
  end

  def drawn(position) = Nokogiri::XML(BoardMap.new(position).svg).tap(&:remove_namespaces!)

  def unit_group(doc, province) = doc.at_css("g.map-unit[data-province='#{province}']")

  let(:layout) { BoardMap::Layout.load }
  let(:anchors) { JSON.parse(Rails.root.join("app/assets/images/map/classic-realistic.anchors.json").read).fetch("areas") }

  def translate(group) = group["transform"].match(/translate\(([-\d.]+) ([-\d.]+)\)/).captures.map(&:to_f)

  # A group scales a drawing made for this many pixels, and sets it centered on the spot.
  def expect_at(group, spot, pixels)
    expect(translate(group)).to eq([ spot.x, spot.y ].map { (_1 - (spot.size / 2)).round(2) })
    expect(group["transform"][/scale\(([\d.]+)\)/, 1].to_f).to be_within(0.0001).of(spot.size / pixels)
  end

  # What the drawing says of every abbreviation, and what the layout says of it for these held places.
  def written(doc) = doc.css("#labels text").map { |text| [ text.text, *%w[x y font-size stroke-width].map { text[_1].to_f } ] }

  def abbreviation(place, held:)
    spot = layout.label(place, held: held)
    name = place.include?("-") ? place.split("-").last : place.upcase
    [ name, spot.x.round(2), spot.y.round(2), spot.size.round(4), (spot.size * 0.2).round(3) ]
  end

  it "draws one unit for each the position holds and one roundel for each supply center" do
    doc = drawn(position)

    expect(doc.css("g.map-unit").size).to eq(3)
    expect(doc.css("g.map-center").size).to eq(34)
  end

  it "draws each unit at the layout's spot and size, with its power and initial" do
    doc = drawn(position)

    { "par" => "par", "stp" => "stp-nc", "lon" => "lon" }.each { |province, place| expect_at(unit_group(doc, province), layout.unit(place), 20) }
    fleet = unit_group(doc, "stp")
    expect([ fleet["data-power"], fleet["data-type"] ]).to eq([ "russia", "fleet" ])
    expect(fleet.at_css("svg")["class"]).to include("unit-icon--russia")
    expect(fleet.at_css(".unit-icon__tag-initial").text).to eq("R")
  end

  it "shows each center's owner or the unowned look and tints only the owned provinces" do
    doc = drawn(position)

    owned = doc.css("g.map-center").to_h { |group| [ group["data-center"], group["data-power"] ] }
    expect(owned.fetch("par")).to eq("france")
    expect(owned.fetch("lon")).to eq("england")
    expect(owned.values.count("unowned")).to eq(32)
    expect(doc.at_css("g.map-center[data-center='par'] svg")["class"]).to include("supply-center-icon--france")

    tinted = doc.css("#areas *[style]").to_h { |area| [ area["id"], area["style"] ] }
    expect(tinted).to eq("par" => "fill:#{BoardMap.tint('france')}", "lon" => "fill:#{BoardMap.tint('england')}")
    expect(BoardMap.tint("france")).to eq("#c8c8d9")
  end

  it "draws each of the 34 markers at the layout's spot for its province, held or empty" do
    doc = drawn(position)

    expect_at(doc.at_css("g.map-center[data-center='par']"), layout.marker("par", held: true), 12)
    expect_at(doc.at_css("g.map-center[data-center='bre']"), layout.marker("bre", held: false), 12)
    RulesEngine.supply_centers.each do |center|
      expect_at(doc.at_css("g.map-center[data-center='#{center}']"), layout.marker(center, held: %w[par lon].include?(center)), 12)
    end
  end

  it "moves each of the 81 abbreviations to its place, coasts included" do
    held = %w[par stp-nc lon]

    expect(written(drawn(position))).to match_array(anchors.keys.map { abbreviation(_1, held: held.include?(_1)) })
  end

  it "draws a province held on a coast with the province's own abbreviation and marker left where they were" do
    doc = drawn(rules_position(units: [ %w[france fleet spa nc], %w[turkey army bul] ]))

    expect(written(doc)).to include(abbreviation("spa-nc", held: true), abbreviation("spa", held: false), abbreviation("spa-sc", held: false),
                                    abbreviation("bul", held: true), abbreviation("bul-ec", held: false), abbreviation("bul-sc", held: false))
    expect_at(doc.at_css("g.map-center[data-center='spa']"), layout.marker("spa", held: false), 12)
    expect_at(doc.at_css("g.map-center[data-center='bul']"), layout.marker("bul", held: true), 12)
  end

  it "sets a dislodged unit beside the one that took its province, over everything else, inside a dashed ring" do
    retreat = rules_position(phase: "retreat", units: [ [ "russia", "army", "stp" ] ], dislodged: [ [ "england", "fleet", "stp", "bar", "nc" ] ])
    doc = drawn(retreat)
    spot = layout.dislodged("stp")

    mark = doc.at_css("g.map-dislodged")
    expect(mark).to eq(doc.root.element_children.last)
    expect(mark.element_children.map(&:name)).to eq(%w[circle g])
    expect_at(mark.at_css("g.map-unit"), spot, 20)
    ring = mark.at_css("circle.map-dislodged__ring")
    expect([ ring["cx"].to_f, ring["cy"].to_f ]).to eq([ spot.x, spot.y ].map { _1.round(2) })
    expect([ ring["r"].to_f, ring["stroke-width"].to_f, *ring["stroke-dasharray"].split.map(&:to_f) ])
      .to eq([ 0.62, 0.077, 0.19, 0.13 ].map { (_1 * spot.size).round(2) })
    expect([ ring["stroke"], ring["fill"] ]).to eq([ BoardMap.colors.fetch("danger"), "none" ])
  end

  it "draws a lone dislodged unit's province as if a unit stood on its place" do
    doc = drawn(rules_position(phase: "retreat", units: [], dislodged: [ [ "england", "fleet", "stp", "bar", "nc" ] ]))

    expect_at(doc.at_css("g.map-dislodged g.map-unit"), layout.dislodged("stp-nc"), 20)
    expect(written(doc)).to include(abbreviation("stp-nc", held: true), abbreviation("stp", held: false))
    expect_at(doc.at_css("g.map-center[data-center='stp']"), layout.marker("stp", held: false), 12)
  end

  it "raises when an abbreviation cannot be matched to its place" do
    Dir.mktmpdir do |directory|
      moved = Pathname(directory).join("base.svg")
      moved.write(BoardMap::DATA.fetch(:base_map).read.sub(%q(x="510.5" y="697.7">ADR), %q(x="511" y="697.7">ADR)))
      stub_const("BoardMap::DATA", BoardMap::DATA.merge(base_map: moved))

      expect { BoardMap.new(position).svg }.to raise_error(RuntimeError, /abbreviations/)
    end
  end

  it "raises when the base map has an abbreviation too few" do
    Dir.mktmpdir do |directory|
      short = Pathname(directory).join("base.svg")
      short.write(BoardMap::DATA.fetch(:base_map).read.sub(%q(<text class="map-label" x="510.5" y="697.7">ADR</text>), ""))
      stub_const("BoardMap::DATA", BoardMap::DATA.merge(base_map: short))

      expect { BoardMap.new(position).svg }.to raise_error(RuntimeError, /abbreviations/)
    end
  end

  it "draws no dislodged mark for a position with none" do
    expect(drawn(position).css("g.map-dislodged")).to be_empty
  end

  it "colors the icons from the tokens in a style of its own, with a white outline behind each silhouette" do
    style = drawn(position).css("style").last.text

    expect(style).to include(".unit-icon--france{color:#744983}", ".supply-center-icon--france .supply-center-icon__disk")
    expect(style).to match(/\.unit-icon__silhouette\{[^}]*stroke:#ffffff;[^}]*paint-order:stroke/)
    expect(style).to include("font-family:ui-monospace,monospace")
  end

  it "holds nothing outside the drawing: no link, script, filter, opacity, web font or phase title" do
    text = BoardMap.new(position).svg
    added = text.split("</style>", 3)[1]

    expect(text).not_to match(/url\(|opacity|<filter|<script|href=|mix-blend|Spring|Movement/i)
    expect(added).not_to include("Plex")
  end

  it "is the same bytes for the same position, loaded separately" do
    again = RulesEngine.load_position(position.to_h)

    expect(BoardMap.new(again).svg).to eq(BoardMap.new(position).svg)
    expect(BoardMap.new(again).fingerprint).to eq(BoardMap.new(position).fingerprint)
  end

  describe "the address" do
    let(:other) { RulesEngine.set_owner(position, center: "par", power: "germany") }

    it "is a SHA-256 in hex that changes with the position" do
      expect(BoardMap.new(position).fingerprint).to match(/\A\h{64}\z/)
      expect(BoardMap.new(other).fingerprint).not_to eq(BoardMap.new(position).fingerprint)
    end

    it "changes with the drawing version" do
      before = BoardMap.new(position).fingerprint
      allow(BoardMap).to receive(:version).and_return("another release")

      expect(BoardMap.new(position).fingerprint).not_to eq(before)
    end

    it "takes a version that changes with the content of any file in the list" do
      Dir.mktmpdir do |directory|
        files = %w[one two].map { |name| Pathname(directory).join(name).tap { |file| file.write(name) } }
        before = BoardMap.digest(files)
        files.last.write("changed")

        expect(BoardMap.digest(files)).not_to eq(before)
      end
    end

    it "lists every data file it reads, its own code, the code it calls and the engine's version" do
      code = %w[app/models/board_map.rb app/models/board_map/layout.rb app/models/rules_engine.rb app/helpers/icon_helper.rb app/helpers/power_badge_helper.rb Gemfile.lock]
      drawings = %w[army-small fleet-small supply-center].map { |name| IconHelper::ICON_DIR.join("#{name}.svg") }
      expect(BoardMap::FILES.map(&:to_s)).to include(*[ *BoardMap::DATA.values, *drawings, *code.map { |file| Rails.root.join(file) } ].map(&:to_s))
      expect(BoardMap::FILES.map { |file| File.file?(file) }).to all(be(true))
    end
  end

  describe ".version" do
    it "is taken once, except in development, where the code it reads is reloaded" do
      BoardMap.version
      expect(BoardMap).not_to receive(:digest)
      BoardMap.version

      allow(Rails.env).to receive(:development?).and_return(true)
      RSpec::Mocks.space.proxy_for(BoardMap).reset
      expect(BoardMap).to receive(:digest).twice.and_return("now")
      2.times { BoardMap.version }
    end
  end

  describe "#cached_svg" do
    before { Rails.cache.clear }

    it "draws once for two instances of the same board" do
      first = BoardMap.new(position)
      second = BoardMap.new(RulesEngine.load_position(position.to_h))
      drawing = first.cached_svg

      expect(second).not_to receive(:svg)
      expect(second.cached_svg).to eq(drawing)
    end

    it "keeps the drawing under the fingerprint" do
      map = BoardMap.new(position)

      expect(map.cached_svg).to eq(Rails.cache.read("board-map/#{map.fingerprint}"))
    end

    %i[read write].each do |step|
      it "draws without the cache when its #{step} raises, and logs one warning with the class only" do
        allow(Rails.cache).to receive(step).and_raise(IOError, "secret detail")
        warnings = []
        allow(Rails.logger).to receive(:warn) { |message| warnings << message }

        expect(BoardMap.new(position).cached_svg).to eq(BoardMap.new(position).svg)
        expect(warnings).to eq([ "Board map cache failed: IOError" ])
      end
    end

    it "lets an error in the drawing itself raise" do
      map = BoardMap.new(position)
      allow(map).to receive(:svg).and_raise(ArgumentError, "broken")

      expect { map.cached_svg }.to raise_error(ArgumentError, "broken")
    end
  end
end
