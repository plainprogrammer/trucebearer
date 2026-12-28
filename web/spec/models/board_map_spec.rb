require "rails_helper"
require_relative "../support/rules_helpers"

# The board map's drawing (docs/architecture.md, "Reference map"). The geometry is in the map's own units: 1000 wide.
RSpec.describe BoardMap do
  include RulesHelpers

  ANCHORS = JSON.parse(Rails.root.join("app/assets/images/map/classic-realistic.anchors.json").read).fetch("areas")
  SCALE = 0.515

  let(:position) do
    rules_position(units: [ [ "france", "army", "par" ], [ "russia", "fleet", "stp", "nc" ], [ "england", "fleet", "lon" ] ],
                   ownership: { "par" => "france", "lon" => "england" })
  end

  def drawn(position) = Nokogiri::XML(BoardMap.new(position).svg).tap(&:remove_namespaces!)

  def unit_group(doc, province) = doc.at_css("g.map-unit[data-province='#{province}']")

  # The translate of a group, and the box its drawing takes up.
  def place(group) = group["transform"].match(/translate\(([-\d.]+) ([-\d.]+)\)/).captures.map(&:to_f)

  def box(group, size) = [ *place(group), size * SCALE ]

  def overlap?(a, b) = a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[2] && b[1] < a[1] + a[2]

  # Where the top left of a drawing of this size goes to be centered on an anchor.
  def centered(anchor, size) = anchor.map { |value| (value - (size * SCALE / 2)).round(2) }

  def place_of(group) = place(group).map { |value| value.round(2) }

  it "draws one unit for each the position holds and one roundel for each supply center" do
    doc = drawn(position)

    expect(doc.css("g.map-unit").size).to eq(3)
    expect(doc.css("g.map-center").size).to eq(34)
  end

  it "stands every unit on its anchor, a coast fleet on its coast's, with its power and initial" do
    doc = drawn(position)

    expect(place_of(unit_group(doc, "par"))).to eq(centered(ANCHORS.dig("par", "unit"), 20))
    fleet = unit_group(doc, "stp")
    expect(place_of(fleet)).to eq(centered(ANCHORS.dig("stp-nc", "unit"), 20))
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
    expect(place_of(doc.at_css("g.map-center[data-center='par']"))).to eq(centered(ANCHORS.dig("par", "sc"), 12))

    tinted = doc.css("#areas *[style]").to_h { |area| [ area["id"], area["style"] ] }
    expect(tinted).to eq("par" => "fill:#{BoardMap.tint('france')}", "lon" => "fill:#{BoardMap.tint('england')}")
    expect(BoardMap.tint("france")).to eq("#c8c8d9")
  end

  it "sets a dislodged unit apart from the one that took its province, over everything else, inside a dashed ring" do
    retreat = rules_position(phase: "retreat", units: [ [ "russia", "army", "stp" ] ], dislodged: [ [ "england", "fleet", "stp", "bar", "nc" ] ])
    doc = drawn(retreat)

    mark = doc.at_css("g.map-dislodged")
    expect(mark).to eq(doc.root.element_children.last)
    dislodged = mark.at_css("g.map-unit")
    standing = doc.css("g.map-unit").find { |group| group["data-power"] == "russia" }
    anchor = ANCHORS.dig("stp", "unit").zip([ -12, 7 ]).map(&:sum)
    expect(place_of(dislodged)).to eq(centered(anchor, 20))
    expect(overlap?(box(standing, 20), box(dislodged, 20))).to be(false)
    ring = mark.at_css("circle.map-dislodged__ring")
    expect([ ring["cx"].to_f, ring["cy"].to_f ]).to eq(anchor.map { |v| v.round(2) })
    expect(ring["stroke-dasharray"]).to be_present
  end

  it "draws a dislodged unit offset from its own anchor when nothing stands in its province" do
    retreat = rules_position(phase: "retreat", units: [], dislodged: [ [ "england", "fleet", "stp", "bar", "nc" ] ])

    expect(place_of(drawn(retreat).at_css("g.map-dislodged g.map-unit")))
      .to eq(centered(ANCHORS.dig("stp-nc", "unit").zip([ -12, 7 ]).map(&:sum), 20))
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

  describe "where a dislodged unit goes" do
    # The base map's province outlines: each path is an absolute move, relative lines and a close, one or more times.
    OUTLINES = Nokogiri::XML(Rails.root.join("app/assets/images/map/classic-realistic.svg").read).tap(&:remove_namespaces!)
      .css("#areas [id]").to_h do |area|
        rings = []
        area["d"].scan(/([Mlz])([^Mlz]*)/) do |command, numbers|
          pairs = numbers.scan(/-?(?:\d+\.?\d*|\.\d+)/).map(&:to_f).each_slice(2)
          rings << [ pairs.first ] if command == "M"
          pairs.each { |dx, dy| rings.last << [ rings.last.last[0] + dx, rings.last.last[1] + dy ] } if command == "l"
        end
        [ area["id"], rings ]
      end

    def inside?(province, (x, y))
      OUTLINES.fetch(province).sum do |ring|
        ring.zip(ring.rotate).count { |(x1, y1), (x2, y2)| (y1 > y) != (y2 > y) && x < ((x2 - x1) * (y - y1) / (y2 - y1)) + x1 }
      end.odd?
    end

    it "is inside its own province at every anchor, and clear of the unit standing there" do
      expect(ANCHORS.size).to eq(81)
      ANCHORS.each do |place, anchor|
        province = place.split("-").first
        offset = BoardMap.dislodged_offset(place)
        expect(inside?(province, anchor.fetch("unit"))).to be(true), "the anchor of #{place}" # the control for the outlines
        expect(inside?(province, anchor.fetch("unit").zip(offset).map(&:sum))).to be(true), "the dislodged mark at #{place}"
        expect(offset.map(&:abs).max).to be > 20 * SCALE, place
      end
    end

    it "takes the province's own way where the usual one would leave it" do
      retreat = rules_position(phase: "retreat", units: [ %w[russia army edi] ], dislodged: [ %w[england army edi yor] ])

      expect(place_of(drawn(retreat).at_css("g.map-dislodged g.map-unit")))
        .to eq(centered(ANCHORS.dig("edi", "unit").zip([ -11, 1 ]).map(&:sum), 20))
    end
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
      code = %w[app/models/board_map.rb app/models/rules_engine.rb app/helpers/icon_helper.rb app/helpers/power_badge_helper.rb Gemfile.lock]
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
