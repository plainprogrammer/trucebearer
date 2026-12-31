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
