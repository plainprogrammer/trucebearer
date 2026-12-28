# The board map's drawing: an SVG made from one position, the copied base map, its anchors, the unit and supply-center icons
# and the color tokens (docs/architecture.md, "Reference map"). It holds nothing of any game, seat or order, so one drawing
# serves every seat and every game with the same board.
class BoardMap
  DIR = Rails.root.join("app/assets/images/map")
  DATA = { base_map: DIR.join("classic-realistic.svg"), anchors: DIR.join("classic-realistic.anchors.json"),
           tokens: Rails.root.join("app/assets/stylesheets/tokens.css") }.freeze
  # Every file the drawing is made from: its own code and the code it calls, the engine's version (Gemfile.lock) and the data
  # files, which are read only through DATA. A file left out would let a release serve an old board from phones for a year.
  FILES = [ __FILE__, Rails.root.join("app/helpers/icon_helper.rb"), Rails.root.join("app/helpers/power_badge_helper.rb"),
            Rails.root.join("Gemfile.lock"), *DATA.values,
            *%w[army-small fleet-small supply-center].map { |name| IconHelper::ICON_DIR.join("#{name}.svg") } ].freeze

  # @return [String] the hex SHA-256 of each file's name and content
  def self.digest(files) = raise(NotImplementedError)

  # @return [String] the drawing version: the digest of FILES, taken once per boot, and on each use in development, where code reloads
  def self.version = raise(NotImplementedError)

  # @return [Object] the position drawn
  attr_reader :position

  def initialize(position) = @position = position

  # @return [String] the hex SHA-256 that names this drawing
  def fingerprint = raise(NotImplementedError)

  # @return [String] the drawing
  def svg = raise(NotImplementedError)

  # @return [String] the drawing, kept in the app's cache under the fingerprint
  def cached_svg = raise(NotImplementedError)
end
