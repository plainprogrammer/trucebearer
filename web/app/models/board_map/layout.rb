class BoardMap
  # Where each mark of the board map stands and how large it is: one fixed rule, and a table of the places where the rule would
  # hide something (docs/design-system.md, "The board map"). All lengths are in the map's units.
  #
  # A mark's spot depends only on its place and on whether that place is held, never on what stands in a neighboring province.
  # So a mark is always found in the same spot, and the whole table can be checked ahead of time.
  class Layout
    # The middle of a mark, and the side of a unit or marker or the font size of an abbreviation.
    Spot = Data.define(:x, :y, :size)

    UNIT_SIDE = 20 * 0.515 * 1.75
    MARKER_SIDE = 12 * 0.515 * 1.25
    LABEL_SIZE = 6.15 * 1.25
    COAST_LABEL_SIZE = 4.62 * 1.25
    RING = 0.62 # the dashed ring's radius, in sides of the unit it surrounds

    # Where the default rule puts a mark, from the middle of the unit that stands on its place.
    PROVINCE_LABEL_BELOW = [ 0.0, 12.96 ].freeze
    COAST_LABEL_BELOW = [ 0.0, 12.0 ].freeze
    MARKER_UPPER_LEFT = [ -12.49, -5.63 ].freeze
    DISLODGED_DOWN_LEFT = [ -21.0, 12.25 ].freeze

    MARKS = %w[unit abbreviation marker dislodged].freeze
    CASES = %w[held empty].freeze
    CHECKS = [ "touches", "leaves the province", "nearer another unit", "leaves the picture" ].freeze
    FIELDS = %w[place mark case offset check reason].freeze

    # @return [Layout] the layout of the copied anchors and the app's table
    def self.load
      new(anchors: JSON.parse(BoardMap::DATA.fetch(:anchors).read).fetch("areas"),
          entries: YAML.safe_load(BoardMap::DATA.fetch(:exceptions).read))
    end

    # @return [Array<Hash>] the table's entries, as they were given
    attr_reader :entries

    # @param anchors [Hash] the anchors file's areas
    # @param entries [Array<Hash>] the exceptions: place, mark, case (none for a dislodged unit), offset, check and reason
    # @raise [ArgumentError] for an entry that is malformed, names something unknown or repeats another, naming it
    def initialize(anchors:, entries:)
      @anchors = anchors
      @entries = entries
      @offsets = entries.each_with_object({}) do |entry, offsets|
        refuse(entry) unless well_formed?(entry)
        key = entry.values_at("place", "mark", "case")
        refuse(entry, "a second entry") if offsets.key?(key)
        offsets[key] = entry["offset"]
      end
    end

    # @param place [String] a province, or a province and a coast ("stp-nc")
    # @return [Spot] where a unit stands on the place
    def unit(place) = spot(shifted(anchor(place, "unit"), place, "unit", "held"), UNIT_SIDE)

    # @param place [String] a place
    # @param held [Boolean] whether the place is held (see {#held_places})
    # @return [Spot] where the place's abbreviation is written
    def label(place, held:)
      coast = place.include?("-")
      base = held ? from_unit(place, coast ? COAST_LABEL_BELOW : PROVINCE_LABEL_BELOW) : anchor(place, "label")
      spot(shifted(base, place, "abbreviation", held ? "held" : "empty"), coast ? COAST_LABEL_SIZE : LABEL_SIZE)
    end

    # An empty province's marker stands where a unit would: the anchors' own marker points are not used.
    #
    # @param place [String] a province with a supply center
    # @param held [Boolean] whether the province place itself is held, not one of its coasts
    # @return [Spot] where the supply-center marker stands
    def marker(place, held:)
      base = held ? from_unit(place, MARKER_UPPER_LEFT) : anchor(place, "unit")
      spot(shifted(base, place, "marker", held ? "held" : "empty"), MARKER_SIDE)
    end

    # @param place [String] the place of the unit standing in the province, or the dislodged unit's own place when none does
    # @return [Spot] where the dislodged unit stands
    def dislodged(place) = spot(shifted(from_unit(place, DISLODGED_DOWN_LEFT), place, "dislodged", nil), UNIT_SIDE)

    # A dislodged unit with no unit standing in its province (the position editor can leave that) is drawn as if one stood on its
    # own place, so that place's abbreviation and marker are where a held one's are.
    #
    # @param standing [Array<String>] the places of the standing units
    # @param dislodged [Array<String>] the places the dislodged units came from
    # @return [Set<String>] the places that count as held
    def held_places(standing, dislodged)
      taken = standing.to_set { |place| province(place) }
      standing.to_set.merge(dislodged.reject { |place| taken.include?(province(place)) })
    end

    private

    def province(place) = place.split("-").first

    def anchor(place, name) = @anchors.fetch(place).fetch(name)

    def add(point, offset) = [ point[0] + offset[0], point[1] + offset[1] ]

    def from_unit(place, offset) = add(shifted(anchor(place, "unit"), place, "unit", "held"), offset)

    def shifted(point, place, mark, state) = add(point, @offsets.fetch([ place, mark, state ], [ 0, 0 ]))

    def spot(point, size) = Spot.new(x: point[0], y: point[1], size: size)

    def well_formed?(entry)
      place, mark, state, offset, check, reason = entry.values_at(*FIELDS)
      (entry.keys - FIELDS).empty? && @anchors.key?(place) && MARKS.include?(mark) && CHECKS.include?(check) &&
        reason.is_a?(String) && !reason.strip.empty? && offset?(offset) && case_fits?(mark, state) &&
        (mark != "marker" || @anchors[place].key?("sc"))
    end

    def offset?(offset) = offset.is_a?(Array) && offset.size == 2 && offset.all?(Numeric) && offset.any? { |value| value != 0 }

    # A unit is only ever drawn on a held place, and a dislodged unit only beside one.
    def case_fits?(mark, state)
      case mark
      when "dislodged" then state.nil?
      when "unit" then state == "held"
      else CASES.include?(state)
      end
    end

    def refuse(entry, why = "a bad entry") = raise(ArgumentError, "board map exceptions: #{why}: #{entry.inspect}")
  end
end
