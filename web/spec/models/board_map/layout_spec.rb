require "rails_helper"
require_relative "../../support/board_map_checks"

# The board map's spots (docs/design-system.md, "The board map"). The geometry is in the map's own units: 1000 wide.
RSpec.describe BoardMap::Layout do
  anchors = BoardMapChecks::ANCHORS
  let(:plain) { described_class.new(anchors: anchors, entries: []) }
  let(:shipped) { described_class.load }

  def at(spot) = [ spot.x, spot.y ]

  def near(point) = point.map { |value| a_value_within(0.01).of(value) }

  def moved(point, dx, dy) = [ point[0] + dx, point[1] + dy ]

  def entry(**fields) = { "place" => "par", "mark" => "unit", "case" => "held", "offset" => [ 1.0, 0.0 ], "check" => "touches", "reason" => "why" }.merge(fields.transform_keys(&:to_s)).compact

  it "stands a held place's unit on the anchor, its abbreviation below and its marker at the upper left" do
    unit = anchors.dig("par", "unit")

    expect(at(plain.unit("par"))).to match(near(unit))
    expect(plain.unit("par").size).to be_within(0.001).of(18.025)
    expect(at(plain.label("par", held: true))).to match(near(moved(unit, 0, 12.96)))
    expect(plain.label("par", held: true).size).to be_within(0.001).of(7.6875)
    expect(at(plain.marker("par", held: true))).to match(near(moved(unit, -12.49, -5.63)))
    expect(plain.marker("par", held: true).size).to be_within(0.001).of(7.725)
    expect(at(plain.label("stp-nc", held: true))).to match(near(moved(anchors.dig("stp-nc", "unit"), 0, 12.0)))
    expect(plain.label("stp-nc", held: true).size).to be_within(0.001).of(5.775)
  end

  it "leaves an empty place's abbreviation on its anchor and puts its marker where a unit would stand" do
    expect(at(plain.label("par", held: false))).to match(near(anchors.dig("par", "label")))
    expect(at(plain.marker("par", held: false))).to match(near(anchors.dig("par", "unit")))
  end

  it "sets a dislodged unit down and to the left of the unit that stands" do
    spot = plain.dislodged("par")

    expect(at(spot)).to match(near(moved(anchors.dig("par", "unit"), -21, 12.25)))
    expect(spot.size).to be_within(0.001).of(18.025)
  end

  it "takes a moved unit's held marks with it" do
    nudged = described_class.new(anchors: anchors, entries: [ entry(offset: [ 4.0, 2.0 ]) ])

    %i[unit dislodged].each { |mark| expect(at(nudged.public_send(mark, "par"))).to match(near(moved(at(plain.public_send(mark, "par")), 4, 2))) }
    %i[label marker].each do |mark|
      expect(at(nudged.public_send(mark, "par", held: true))).to match(near(moved(at(plain.public_send(mark, "par", held: true)), 4, 2)))
      expect(at(nudged.public_send(mark, "par", held: false))).to match(near(at(plain.public_send(mark, "par", held: false))))
    end
  end

  it "counts a lone dislodged unit's place as held, and no other dislodged unit's" do
    expect(plain.held_places([ "par", "stp-nc" ], [ "par", "mun", "stp" ])).to eq(Set["par", "stp-nc", "mun"])
  end

  {
    "an unknown place" => { place: "xyz" }, "an unknown mark" => { mark: "flag" }, "an unknown case" => { case: "both" },
    "an unknown check" => { check: "looks odd" }, "no reason" => { reason: " " }, "a change of nothing" => { offset: [ 0.0, 0.0 ] },
    "a unit that is not held" => { case: "empty" }, "no case" => { case: nil }, "a case on a dislodged mark" => { mark: "dislodged" },
    "a marker with no supply center" => { place: "bur", mark: "marker" }, "a marker on a coast" => { place: "stp-nc", mark: "marker" }
  }.each do |fault, fields|
    it "refuses an entry with #{fault}, naming it" do
      expect { described_class.new(anchors: anchors, entries: [ entry(**fields) ]) }.to raise_error(ArgumentError, /#{entry(**fields)["place"]}/)
    end
  end

  it "refuses two entries for one place, mark and case" do
    expect { described_class.new(anchors: anchors, entries: [ entry, entry(offset: [ 2.0, 0.0 ]) ]) }.to raise_error(ArgumentError, /par/)
  end

  it "gives every mark its size at every place" do
    BoardMapChecks::ANCHORS.each do |place, anchor|
      font = place.include?("-") ? 5.775 : 7.6875
      spots = [ shipped.unit(place), shipped.label(place, held: true), shipped.label(place, held: false), shipped.dislodged(place) ]
      sizes = [ 18.025, font, font, 18.025 ]
      if anchor.key?("sc")
        spots += [ shipped.marker(place, held: true), shipped.marker(place, held: false) ]
        sizes += [ 7.725, 7.725 ]
      end

      expect(spots.map(&:size)).to match(sizes.map { a_value_within(0.001).of(_1) }), place
    end
  end

  it "knows which marks one position can show together" do
    one = ->((kind, place, need)) { BoardMapChecks::Mark.new(kind:, place:, need:, middle: [ 0, 0 ], box: [ 0, 0, 0, 0 ]) }
    {
      [ [ :label, "stp", :here ], [ :label, "stp", :away ] ] => false,
      [ [ :unit, "stp", :here ], [ :unit, "stp-nc", :here ] ] => false,
      [ [ :unit, "stp-nc", :here ], [ :marker, "stp", :away ] ] => true,
      [ [ :unit, "stp-nc", :here ], [ :marker, "stp", :here ] ] => false,
      [ [ :dislodged, "stp", :here ], [ :dislodged, "stp-nc", :here ] ] => false,
      [ [ :unit, "par", :here ], [ :dislodged, "par", :here ] ] => true,
      [ [ :unit, "par", :here ], [ :unit, "bur", :here ] ] => true
    }.each do |(first, second), answer|
      expect(BoardMapChecks.together?(one.(first), one.(second))).to be(answer), "#{first} with #{second}"
    end
  end

  it "sees a border that cuts into a marker's disc" do
    spot = [ 374.8, 457.4 ]
    disc = BoardMapChecks::DISC
    rim = (0..7).map { |i| [ spot[0] + (disc * Math.cos(i * Math::PI / 4)), spot[1] + (disc * Math.sin(i * Math::PI / 4)) ] }

    expect([ spot, *rim ].all? { BoardMapChecks.inside?("hol", _1) }).to be(true) # the control
    expect(BoardMapChecks.clear_of_border?("hol", spot, disc)).to be(false)
  end

  it "measures the share of a square that lies inside a province, its islands left out" do
    expect(BoardMapChecks.share("bel", [ 337.5, 498.0 ])).to be_within(0.01).of(0.61)
    expect(BoardMapChecks.share("nao", [ 249.0, 303.5 ], 3)).to be < 0.05 # nearly all of it is an island in the sea
  end

  it "takes a dislodged unit with too little of its square in its province as leaving it" do
    low = described_class.new(anchors: anchors, entries: [ entry(place: "bel", mark: "dislodged", case: nil, offset: [ -4.6, -23.0 ]) ])

    expect(BoardMapChecks.inside?("bel", [ 337.5, 498.0 ])).to be(true) # the control: its middle is inside
    expect(BoardMapChecks.violations(low).map { "#{_1.check}: #{_1.detail}" }).to include("leaves the province: dislodged bel")
  end

  it "covers every mark in every case" do
    expect(BoardMapChecks.marks(plain).map(&:kind).tally).to eq(unit: 81, dislodged: 81, label: 162, marker: 68)
  end

  it "finds each kind of fault when there is one" do
    bad = described_class.new(anchors: anchors, entries: [
      entry(place: "par", mark: "marker", offset: [ 12.49, 5.63 ]), entry(place: "tun", mark: "dislodged", case: nil, offset: [ 0.0, 30.0 ]),
      entry(place: "bur", mark: "abbreviation", offset: [ 0.0, 60.0 ])
    ])

    here = ->(faults) { faults.select { |fault| (fault.places & %w[par tun bur]).any? }.map { "#{_1.check}: #{_1.detail}" } }

    faults = [
      a_string_matching(/\Atouches: .*unit par.*marker par|\Atouches: .*marker par.*unit par/),
      "leaves the province: dislodged tun", "leaves the picture: dislodged tun", a_string_matching(%r{\Anearer another unit: bur /})
    ]

    # The control: the default spots have none of the three faults that the moves make on their own.
    expect(here.(BoardMapChecks.violations(plain))).not_to include(faults[0], faults[2], faults[3])
    expect(here.(BoardMapChecks.violations(bad))).to include(*faults)
  end

  it "hides nothing and leaves no province, over every anchor and every case" do
    faults = BoardMapChecks.violations(shipped)

    expect(faults).to be_empty, faults.first(20).map { "#{_1.check}: #{_1.detail}" }.join("\n")
  end

  it "has no entry the checks do not need" do
    layout = shipped
    unneeded = layout.entries.reject do |one|
      without = described_class.new(anchors: anchors, entries: layout.entries - [ one ])
      BoardMapChecks.violations(without).any? { _1.check == one["check"] && _1.places.include?(one["place"]) }
    end

    expect(unneeded).to be_empty
  end
end
