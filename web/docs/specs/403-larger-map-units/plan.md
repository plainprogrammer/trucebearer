# Implementation Plan: Larger units and abbreviations on the board map

**Goal:** The board map draws units at 1.75 times and abbreviations and markers at 1.25 times today's size, from a fixed rule and a small table of exceptions that the suite checks over every anchor.
**Spec:** docs/specs/403-larger-map-units/spec.md (v2.0.1)
**Decisions:** none
**Created:** 2026-12-31

## Global Constraints

- All paths are under `web/`. Change nothing outside it.
- Never edit `app/assets/images/map/` or `app/assets/images/icons/`, add a file to them, or read `assets/map/`.
- Do not change the icon helpers.
- No new dependency. YAML and JSON are Ruby's own.
- Code comments and test descriptions give the reason or point at a document and heading. They cite no spec, Issue or criterion number.
- Plain, short words in everything a person reads. No copied rules text.
- `BoardMap::Layout` and `BoardMap` carry docstrings (the app documents its models with YARD).
- Targeted specs: `mise x -- bundle exec rspec spec/models spec/styles spec/assets spec/docs spec/system/board_map_spec.rb`. One run at a time. The full suite needs the coordinator's slot.
- Style: `mise x -- bin/rubocop` reports no offense.
- Each commit ends `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **The checks pass because they compare too little.** The pairs that "can be on the board together" decide what is checked. Pinned in T0: "finds each kind of fault when there is one", "knows which marks one position can show together", "sees a border that cuts into a marker's disc" and "covers every mark in every case".
2. **A base-map label moved to the wrong place.** Labels carry no name and "sc" occurs three times. Pinned in T2: "moves each of the 81 abbreviations to its place, coasts included".
3. **A state the drawing gets wrong:** a unit on a coast, a unit on a province place that has coasts, a dislodged unit with no standing unit. Pinned in T2: "draws a province held on a coast" and "draws a lone dislodged unit's province as held".
4. **A moved unit leaves its own marks behind.** Pinned in T0: "takes a moved unit's held marks with it".
5. **A phone keeps an old picture** because a new file is not in the drawing's version. Pinned in T2: "lists every data file it reads".

## Wave 0: Contracts and Stubs

### Task T0: Contracts and stubs

**Implements:** FR-2, FR-3
**Satisfies:** AC-2.1, AC-2.2, AC-2.4 to AC-2.9, AC-3.2, AC-3.3, AC-4.2, AC-4.3
**Files:**
- Create: `app/models/board_map/layout.rb` (stub), `app/models/board_map/exceptions.yml` (empty list `[]`), `spec/support/board_map_checks.rb`, `spec/models/board_map/layout_spec.rb`

**Interfaces:**
- Consumes: nothing.
- Produces: `BoardMap::Layout::Spot(x: Float, y: Float, size: Float)`; `Layout.load -> Layout`; `Layout.new(anchors: Hash, entries: Array<Hash>)`; `#entries -> Array<Hash>`; `#unit(place) -> Spot`; `#label(place, held: Boolean) -> Spot` (size is the font size); `#marker(place, held: Boolean) -> Spot`; `#dislodged(place) -> Spot`; `#held_places(standing, dislodged) -> Set<String>`; `BoardMapChecks.violations(layout) -> Array<Violation(check: String, places: Array<String>, detail: String)>`; `BoardMapChecks.inside?(province, [x, y]) -> Boolean`; `BoardMapChecks::ANCHORS`.

**Test cases:** as written in the block below.

**Depends on:** nothing
**Wave:** 0

```ruby
# app/models/board_map/layout.rb
class BoardMap
  # Where each mark of the board map stands and how large it is: one fixed rule, and a table of the places where the rule would
  # hide something (docs/design-system.md, "The board map"). All lengths are in the map's units.
  class Layout
    Spot = Data.define(:x, :y, :size) # the middle, and the side of a unit or marker or the font size of an abbreviation

    UNIT_SIDE = 20 * 0.515 * 1.75
    MARKER_SIDE = 12 * 0.515 * 1.25
    LABEL_SIZE = 6.15 * 1.25
    COAST_LABEL_SIZE = 4.62 * 1.25
    RING = 0.62 # the dashed ring's radius, in sides of the unit it surrounds

    def self.load = raise(NotImplementedError)
    def initialize(anchors:, entries:) = raise(NotImplementedError)
    def entries = raise(NotImplementedError)
    def unit(place) = raise(NotImplementedError)
    def label(place, held:) = raise(NotImplementedError)
    def marker(place, held:) = raise(NotImplementedError)
    def dislodged(place) = raise(NotImplementedError)
    def held_places(standing, dislodged) = raise(NotImplementedError)
  end
end
```

```ruby
# spec/support/board_map_checks.rb
# What the board map must hold over every anchor (docs/design-system.md, "The board map"). The sizes are written here again, not
# read from the drawing, so a wrong size there fails.
module BoardMapChecks
  DIR = Rails.root.join("app/assets/images/map")
  ANCHORS = JSON.parse(DIR.join("classic-realistic.anchors.json").read).fetch("areas")
  # The base map's province outlines: each path is an absolute move, relative lines and a close, one or more times.
  OUTLINES = Nokogiri::XML(DIR.join("classic-realistic.svg").read).tap(&:remove_namespaces!).css("#areas [id]").to_h do |area|
    rings = []
    area["d"].scan(/([Mlz])([^Mlz]*)/) do |command, numbers|
      pairs = numbers.scan(/-?(?:\d+\.?\d*|\.\d+)/).map(&:to_f).each_slice(2)
      rings << [ pairs.first ] if command == "M"
      pairs.each { |dx, dy| rings.last << [ rings.last.last[0] + dx, rings.last.last[1] + dy ] } if command == "l"
    end
    [ area["id"], rings ]
  end

  UNIT_SIDE = 18.025
  MARKER_AREA = 7.725 * 7 / 8 # the square that just holds the disc the artwork draws
  DISC = 7.725 * 7 / 16
  REACH = 0.62 + (0.077 / 2) # the ring and half its line, in sides
  FONT = 7.6875
  COAST_FONT = 5.775
  CHARACTER = 0.66 # of the font size: wider than the monospace fonts phones have
  NEAR = 0.9 # an abbreviation's own unit is at most this much of the way to any other
  PICTURE = [ 0.0, 0.0, 1000.0, 937.5 ].freeze

  Mark = Data.define(:kind, :place, :need, :middle, :box) # need: whether its place is held (:here) or is not (:away)
  Violation = Data.define(:check, :places, :detail)

  module_function

  def province(place) = place.split("-").first

  def inside?(province, (x, y))
    OUTLINES.fetch(province).sum do |ring|
      ring.zip(ring.rotate).count { |(x1, y1), (x2, y2)| (y1 > y) != (y2 > y) && x < ((x2 - x1) * (y - y1) / (y2 - y1)) + x1 }
    end.odd?
  end

  def distance((ax, ay), (bx, by)) = Math.hypot(ax - bx, ay - by)

  def around((x, y), wide, high = wide) = [ x - (wide / 2), y - (high / 2), x + (wide / 2), y + (high / 2) ]

  def mark(kind, place, need, spot)
    middle = [ spot.x, spot.y ]
    box = case kind
    when :label
      characters, font = place.include?("-") ? [ 2, COAST_FONT ] : [ 3, FONT ]
      around(middle, ((CHARACTER * characters) + 0.2) * font, font)
    when :marker then around(middle, MARKER_AREA)
    when :unit then around(middle, UNIT_SIDE)
    else around(middle, spot.size) # a dislodged unit may be at 85%
    end
    Mark.new(kind:, place:, need:, middle:, box:)
  end

  # Every mark in every case: a dislodged mark is filed under the place of the unit it stands beside.
  def marks(layout)
    ANCHORS.flat_map do |place, anchor|
      list = [ mark(:unit, place, :here, layout.unit(place)), mark(:dislodged, place, :here, layout.dislodged(place)),
               mark(:label, place, :here, layout.label(place, held: true)), mark(:label, place, :away, layout.label(place, held: false)) ]
      next list unless anchor.key?("sc")

      list + [ mark(:marker, place, :here, layout.marker(place, held: true)), mark(:marker, place, :away, layout.marker(place, held: false)) ]
    end
  end

  # Could one position show both? A province holds at most one standing unit and, with it or alone, at most one dislodged unit.
  def together?(one, other)
    return true unless province(one.place) == province(other.place)
    return false if one.kind == :dislodged && other.kind == :dislodged

    held = [ one, other ].select { _1.need == :here }.map(&:place).uniq
    held.size < 2 && [ one, other ].none? { _1.need == :away && held.include?(_1.place) }
  end

  # A shared edge is not touching.
  def overlap?(a, b) = [ a[2], b[2] ].min - [ a[0], b[0] ].max > 1e-6 && [ a[3], b[3] ].min - [ a[1], b[1] ].max > 1e-6

  def violations(layout)
    list = marks(layout)
    touching(list) + outside(list) + beyond(list) + astray(list)
  end

  def touching(list)
    sorted = list.sort_by { _1.box[0] }
    sorted.each_with_index.flat_map do |one, index|
      sorted.drop(index + 1).take_while { _1.box[0] < one.box[2] }.filter_map do |other|
        next unless overlap?(one.box, other.box) && together?(one, other)

        Violation.new(check: "touches", places: [ one.place, other.place ], detail: "#{one.kind} #{one.place} / #{other.kind} #{other.place}")
      end
    end
  end

  # No stretch of the province's outline is nearer the point than the radius. Points on a disc's rim are not enough: a border can
  # cut in between two of them.
  def clear_of_border?(province, (x, y), radius)
    OUTLINES.fetch(province).all? do |ring|
      ring.zip(ring.rotate).all? do |(ax, ay), (bx, by)|
        dx = bx - ax
        dy = by - ay
        long = (dx * dx) + (dy * dy)
        along = long.zero? ? 0.0 : ((((x - ax) * dx) + ((y - ay) * dy)) / long).clamp(0.0, 1.0)
        Math.hypot(x - ax - (along * dx), y - ay - (along * dy)) >= radius
      end
    end
  end

  # A marker's whole disc, the middle of everything else. An abbreviation below a unit may cross the border.
  def outside(list)
    list.reject { _1.kind == :label && _1.need == :here }.filter_map do |mark|
      home = province(mark.place)
      next if inside?(home, mark.middle) && (mark.kind != :marker || clear_of_border?(home, mark.middle, DISC))

      Violation.new(check: "leaves the province", places: [ mark.place ], detail: "#{mark.kind} #{mark.place}")
    end
  end

  def beyond(list)
    list.filter_map do |mark|
      box = mark.kind == :dislodged ? around(mark.middle, (mark.box[2] - mark.box[0]) * REACH * 2) : mark.box
      next if box[0] >= PICTURE[0] && box[1] >= PICTURE[1] && box[2] <= PICTURE[2] && box[3] <= PICTURE[3]

      Violation.new(check: "leaves the picture", places: [ mark.place ], detail: "#{mark.kind} #{mark.place}")
    end
  end

  def astray(list)
    units = list.select { %i[unit dislodged].include?(_1.kind) }
    own = units.select { _1.kind == :unit }.index_by(&:place)
    list.select { _1.kind == :label && _1.need == :here }.flat_map do |label|
      mine = distance(label.middle, own.fetch(label.place).middle)
      units.reject { province(_1.place) == province(label.place) }.filter_map do |unit|
        next if mine <= NEAR * distance(label.middle, unit.middle)

        Violation.new(check: "nearer another unit", places: [ label.place, unit.place ], detail: "#{label.place} / #{unit.kind} #{unit.place}")
      end
    end
  end
end
```

```ruby
# spec/models/board_map/layout_spec.rb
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
    expect(plain.held_places([ "par", "stp-nc" ], [ "par", "mun", "stp" ])).to eq(Set[ "par", "stp-nc", "mun" ])
  end

  {
    "an unknown place" => { place: "xyz" }, "an unknown mark" => { mark: "flag" }, "an unknown case" => { case: "both" },
    "an unknown check" => { check: "looks odd" }, "no reason" => { reason: " " }, "a change of nothing" => { offset: [ 0.0, 0.0 ] },
    "a unit that is not held" => { case: "empty" }, "no case" => { case: nil }, "a case on a dislodged mark" => { mark: "dislodged" },
    "a marker with no supply center" => { place: "bur", mark: "marker" }, "a marker on a coast" => { place: "stp-nc", mark: "marker" },
    "a size on a unit" => { size: 0.85 }, "a size that is not 0.85" => { mark: "dislodged", case: nil, size: 0.5 }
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
      sizes = [ 18.025, font, font, place == "lvp" ? 15.32125 : 18.025 ]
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

  it "covers every mark in every case" do
    expect(BoardMapChecks.marks(plain).map(&:kind).tally).to eq(unit: 81, dislodged: 81, label: 162, marker: 68)
  end

  it "finds each kind of fault when there is one" do
    bad = described_class.new(anchors: anchors, entries: [
      entry(place: "par", mark: "marker", offset: [ 12.49, 5.63 ]), entry(place: "tun", mark: "dislodged", case: nil, offset: [ 0.0, 30.0 ]),
      entry(place: "bur", mark: "abbreviation", offset: [ 0.0, 60.0 ])
    ])

    here = ->(faults) { faults.select { |fault| (fault.places & %w[par tun bur]).any? }.map { "#{_1.check}: #{_1.detail}" } }

    expect(here.(BoardMapChecks.violations(plain)).grep(/(par|tun|bur)\b/)).to be_empty # the control
    expect(here.(BoardMapChecks.violations(bad))).to include(
      a_string_matching(/\Atouches: .*unit par.*marker par|\Atouches: .*marker par.*unit par/),
      "leaves the province: dislodged tun", "leaves the picture: dislodged tun", a_string_matching(%r{\Anearer another unit: bur /})
    )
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

  it "draws one dislodged unit at 85%, at Liverpool" do
    small = shipped.entries.select { _1.key?("size") }

    expect(small.map { [ _1["place"], _1["mark"], _1["size"] ] }).to eq([ [ "lvp", "dislodged", 0.85 ] ])
  end
end
```

Run `mise x -- bundle exec rspec spec/models/board_map/layout_spec.rb` and confirm it FAILS with `NotImplementedError`. Commit: `test(403): add the board map layout contract tests`.

## Wave 1: The spots

### Task T1: The rule and the table

**Files:**
- Modify: `app/models/board_map/layout.rb`, `app/models/board_map/exceptions.yml`, `app/models/board_map.rb` (only `DATA`)

**Interfaces:**
- Consumes: the T0 signatures.
- Produces: the same, working. Entries are hashes with string keys `place`, `mark` (`unit`, `abbreviation`, `marker`, `dislodged`), `case` (`held`, `empty`; absent on dislodged), `offset` ([dx, dy] from the default spot), `size` (optional, 0.85), `check` (`touches`, `leaves the province`, `nearer another unit`, `leaves the picture`), `reason`. The held default spots and the dislodged default are measured from where the unit stands, its own entry included.

**Test cases:** every case in `spec/models/board_map/layout_spec.rb` passes.

**Implementation notes:** keep the class small: one private `offset(place, mark, case)`, the validation in the constructor, no search. `load` reads `BoardMap::DATA` (`anchors`, `exceptions`), so T1 adds `exceptions:` to `DATA`. Find the entries with `BoardMapChecks.violations`, starting from the trial's: units `den` [6, 0] and `ven` [3, 0]; markers `hol`, `lon`, `lvp`, `nap`, `rom` held; abbreviations `bul-sc`, `edi`, `lvp`, `nap`, `ven` empty; 22 dislodged. The trial measured borders on a half-unit grid, so a few of its spots sit just over a border and move by 1 unit or less. A throwaway search script may be written in the scratchpad; it is never committed. Drop every entry the "no entry the checks do not need" test names. If a place cannot be met, stop and ask; never weaken a check. Report the final entry count by mark and case, and the time the layout spec takes (`--profile`).

**Implements:** FR-2, FR-3 | **Satisfies:** AC-2.1, AC-2.2, AC-2.4 to AC-2.9, AC-3.2, AC-3.3, AC-4.2, AC-4.3
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: The drawing

### Task T2: Compose the drawing from the layout

**Files:**
- Modify: `app/models/board_map.rb`, `spec/models/board_map_spec.rb`, `spec/styles/map_colors_spec.rb`, `spec/system/board_map_spec.rb`

**Interfaces:**
- Consumes: `BoardMap::Layout.load` and its methods.
- Produces: `BoardMap#svg -> String` (unchanged signature). `BoardMap::FILES` includes `layout.rb` and `exceptions.yml`. `DISLODGED_OFFSET`, `DISLODGED_EXCEPTIONS`, `RING_RADIUS` and `BoardMap.dislodged_offset` are removed.

**Implementation notes:**
- A unit is `unit_icon(..., size: 20)` scaled by `spot.size / 20`; a marker `supply_center_icon(..., size: 12)` scaled by `spot.size / 12`.
- Held places: `layout.held_places(standing places, dislodged places)`. A center's marker is held when its province place is in that set; an abbreviation when its place is.
- Abbreviations: the base map's `#labels` text elements are matched to places by the anchors' `label` point; unless the 81 match one to one, raise. Each gets `x`, `y`, `font-size` and `stroke-width` (0.2 of the font size). The drawing's own style adds `.map-label` with `stroke` `on-power`, `paint-order:stroke` and `stroke-linejoin:round`.
- A dislodged unit is placed by `layout.dislodged(place of the standing unit in its province, or its own place)`. The ring has radius `0.62`, line `0.077`, dash `0.19` and gap `0.13` of the spot's size, and is drawn before its unit.
- In `spec/models/board_map_spec.rb` these fail by design and are replaced by the cases below: "stands every unit on its anchor, a coast fleet on its coast's, with its power and initial" (keep its power and initial checks), "shows each center's owner or the unowned look and tints only the owned provinces" (keep its owner and tint checks), and the dislodged-offset tests, whose rules the layout spec holds now.

**Test cases:**
- "draws each unit at the layout's spot and size" — Given a position with units at `par`, `stp-nc` and `lon`, when drawn, then each `g.map-unit`'s translate is the spot less half its size and its scale is size / 20.
- "draws each of the 34 markers at the layout's spot" — Given `par` held and `bre` empty, then `par`'s marker is at the held spot and `bre`'s at the empty spot, scale size / 12.
- "moves each of the 81 abbreviations to its place, coasts included" — Given any position, then there are 81 `.map-label` texts, each at the layout's spot for its place and state, with font size 7.6875 or 5.775 and stroke width a fifth of it.
- "draws a province held on a coast" — Given a fleet at `spa` `nc`, then "nc" is at the held spot, and "SPA", "sc" and Spain's marker are at their empty spots; given an army at `bul`, then both Bulgarian coast abbreviations are at their empty spots.
- "draws a lone dislodged unit's province as held" — Given a dislodged unit at `stp` `nc` and no unit in St Petersburg, then the mark is at `layout.dislodged("stp-nc")`, "nc" is at its held spot and the St Petersburg marker at its empty spot.
- "sets a dislodged unit beside the one that took its province" — Given a retreat with a unit standing, then the mark is at `layout.dislodged(standing place)`, the ring's radius is 0.62 of its size, its stroke the `danger` color, its width 0.077, its dash 0.19 and its gap 0.13 of the size, the ring comes before the unit, and the group is the root's last child.
- "draws the Liverpool mark smaller, ring and all" — Given a unit at `lvp` with a dislodged unit, then the mark's scale and ring radius are 85% of the full ones.
- "raises when an abbreviation cannot be matched" — Given a base map with one label moved, when drawn, then it raises.
- "lists every data file it reads" — `FILES` includes `layout.rb` and every value of `DATA`, the exceptions file among them.
- `spec/styles/map_colors_spec.rb`, "keeps the abbreviations readable on every fill and on their outline" — `text` is at least 4.5:1 against `on-power`, the fills the base map's own style gives `.map-frame`, `.map-neutral`, `.map-area--land`, `.map-area--sea` and `.map-area--impassable`, and each owner's tint.
- `spec/system/board_map_spec.rb`, "paints the abbreviations with their outline, none wider than the checks assume" — Given the image opened in the browser, then 81 labels have computed `fill` the `text` color, `paint-order` starting `stroke`, stroke the `on-power` color, and `getComputedTextLength()` at most 0.66 × characters × font size.

**Implements:** FR-1, FR-4 | **Satisfies:** AC-1.1 to AC-1.6, AC-2.3, AC-3.1, AC-3.4, AC-4.1
**Depends on:** T1
**Wave:** 2

## Wave 3: The documents

### Task T3: Say what is drawn

**Files:**
- Modify: `docs/design-system.md`, `docs/behavior/board.md`, `CHANGELOG.md`
- Delete: `docs/specs/403-larger-map-units/` (after the implementation review is clean)

**Interfaces:**
- Consumes: the built behavior.
- Produces: nothing code reads.

**Test cases:**
- "design-system.md, The board map" states the sizes, the small drawings and why, the outline, the placement rule with its default offsets, what an entry is and the checks it must meet, the dislodged rule with the ring and Liverpool's 85%, the accepted ring crossings and the width assumption. Each is a present-tense fact with its reason.
- "design-system.md, elsewhere": "Units and supply centers" no longer says the map draws units at 20 units; the palette's "Used for" line of `on-power` names the map's outlines.
- "behavior/board.md" names the layout and exception files among those in the drawing's address.
- "CHANGELOG.md" has under "Unreleased" one line a player understands.
- `mise x -- bundle exec rspec spec/docs` passes with the spec folder deleted.

**Implements:** FR-5 | **Satisfies:** all
**Depends on:** T2
**Wave:** 3

## Wave 4: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** all earlier waves
**Wave:** 4

- Run the targeted command and rubocop; then ask for the slot and run the full suite.
- Draw the crowded and retreat positions from the real code (at the column's width and pinched three times), look at them, and send the paths to the coordinator before the implementation review.
- Check every acceptance criterion against evidence.
- Publish pull request media with `bin/pr-media` from `spec/system/board_map_media_spec.rb`.
