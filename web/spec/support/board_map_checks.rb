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
    else around(middle, UNIT_SIDE) # a unit, standing or dislodged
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
