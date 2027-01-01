# The board map's drawing: an SVG made from one position, the copied base map, its anchors, the unit and supply-center icons
# and the color tokens (docs/architecture.md, "Reference map"; the look is in docs/design-system.md, "The board map"). It holds nothing of any game, seat or order, so one drawing
# serves every seat and every game with the same board. The image is shown on its own, so it gets no page stylesheet: every
# color is written into it. Where each mark stands and how large it is comes from BoardMap::Layout.
class BoardMap
  include IconHelper # the only way to draw a unit or a supply center

  DIR = Rails.root.join("app/assets/images/map")
  DATA = { base_map: DIR.join("classic-realistic.svg"), anchors: DIR.join("classic-realistic.anchors.json"),
           tokens: Rails.root.join("app/assets/stylesheets/tokens.css"),
           exceptions: Rails.root.join("app/models/board_map/exceptions.yml") }.freeze
  # Every file the drawing is made from: its own code and the code it calls, the engine's version (Gemfile.lock) and the data
  # files, which are read only through DATA. A file left out would let a release serve an old board from phones for a year.
  FILES = [ __FILE__, Rails.root.join("app/models/board_map/layout.rb"), Rails.root.join("app/models/rules_engine.rb"), Rails.root.join("app/helpers/icon_helper.rb"),
            Rails.root.join("app/helpers/power_badge_helper.rb"),
            Rails.root.join("Gemfile.lock"), *DATA.values,
            *%w[army-small fleet-small supply-center].map { |name| IconHelper::ICON_DIR.join("#{name}.svg") } ].freeze

  UNIT_PIXELS = 20 # below 24, so the artwork's small drawings, the bolder ones, are used
  CENTER_PIXELS = 12
  # The dashed ring round a dislodged unit: its line, its dash and its gap, in sides of that unit (Layout::RING is its radius).
  RING_LINE, RING_DASH, RING_GAP = 0.077, 0.19, 0.13
  TINT = 0.2 # the owner's share of a tinted province; the rest is the land color

  # @return [String] the hex SHA-256 of each file's name and content
  def self.digest(files)
    files.each_with_object(Digest::SHA256.new) do |file, digest|
      content = File.binread(file)
      digest << "#{File.basename(file)}\0#{content.bytesize}\0" << content
    end.hexdigest
  end

  # @return [String] the drawing version: the digest of FILES, taken once per boot, and on each use in development, where code reloads
  def self.version
    return digest(FILES) if Rails.env.development?

    @version ||= digest(FILES)
  end

  # @return [Hash{String=>String}] the color tokens, by name without the --color- prefix
  def self.colors = DATA.fetch(:tokens).read.scan(/--color-([a-z-]+):\s*(#\h{6});/).to_h

  # @return [String] the pale form of a power's color that fills the province of a center it owns
  def self.tint(power, colors = self.colors)
    owner, land = [ colors.fetch("power-#{power}"), colors.fetch("ice-pale") ].map { |hex| hex.delete("#").scan(/../).map { |pair| pair.to_i(16) } }
    "#" + owner.zip(land).map { |o, l| format("%02x", ((TINT * o) + ((1 - TINT) * l)).round) }.join
  end

  # @return [Object] the position drawn
  attr_reader :position

  def initialize(position) = @position = position

  # @return [String] the hex SHA-256 that names this drawing
  def fingerprint = @fingerprint ||= Digest::SHA256.hexdigest("#{self.class.version}\n#{JSON.generate(position.to_h)}")

  # @return [String] the drawing
  def svg
    @colors = self.class.colors
    @anchors = JSON.parse(DATA.fetch(:anchors).read).fetch("areas")
    @layout = Layout.load
    held = @layout.held_places(position.units.map { place_of(_1) }, position.dislodged_units.map { place_of(_1.unit) })
    document = Nokogiri::XML(DATA.fetch(:base_map).read, &:strict)
    tint_provinces(document)
    write_abbreviations(document, held)
    [ own_style, group("map-centers", center_marks(held)), group("map-units", position.units.map { |unit| unit_mark(unit, @layout.unit(place_of(unit))) }),
      (dislodged_marks unless position.dislodged_units.empty?) ].compact.each { |part| document.root.add_child(part) }
    document.root.to_xml(encoding: "UTF-8", save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
  end

  # The drawing through the app's cache. A cache that fails only costs the time of drawing again.
  #
  # @return [String] the drawing
  def cached_svg
    key = "board-map/#{fingerprint}"
    stored = through_cache { Rails.cache.read(key) }
    return stored if stored.is_a?(String)

    svg.tap { |drawing| through_cache { Rails.cache.write(key, drawing) } unless stored == :failed }
  end

  private

  # Only the cache call is rescued: an error in the drawing is a fault to see, not to hide.
  def through_cache
    yield
  rescue StandardError => error
    Rails.logger.warn("Board map cache failed: #{error.class}")
    :failed
  end

  # A style on the area's own path: the base map's embedded rule would beat a presentation attribute.
  def tint_provinces(document)
    areas = document.xpath("//*[@id]").index_by { |node| node["id"] }
    owners.each { |center, power| areas.fetch(center)["style"] = "fill:#{self.class.tint(power, @colors)}" }
  end

  def owners = position.ownership.to_h { |center, power| [ center.to_s, power.to_s ] }

  # The base map's abbreviations carry no name, so each is known by where it is written: the anchors' label point.
  def write_abbreviations(document, held)
    places = @anchors.to_h { |place, points| [ points.fetch("label").map(&:to_f), place ] }
    texts = document.css("#labels text").to_a
    named = texts.map { |text| places[[ text["x"].to_f, text["y"].to_f ]] }
    unless texts.size == @anchors.size && named.compact.uniq.size == @anchors.size
      raise "board map: the base map's abbreviations do not match the anchors' label points one to one"
    end

    texts.zip(named).each do |text, place|
      spot = @layout.label(place, held: held.include?(place))
      text["x"], text["y"] = spot.x.round(2).to_s, spot.y.round(2).to_s
      text["font-size"] = spot.size.round(4).to_s
      text["stroke-width"] = (spot.size * 0.2).round(3).to_s
    end
  end

  def own_style
    white = @colors.fetch("on-power")
    powers = PowerBadgeHelper::POWER_NAMES.keys
    rules = [ ".map-label{stroke:#{white};stroke-linejoin:round;paint-order:stroke}",
              ".unit-icon,.supply-center-icon{color:#{@colors.fetch('text')}}",
              *powers.map { |power| ".unit-icon--#{power}{color:#{@colors.fetch("power-#{power}")}}" },
              ".unit-icon__silhouette{stroke:#{white};stroke-width:2.2;paint-order:stroke}",
              ".unit-icon__tag-tile{fill:#{white};stroke:currentColor}",
              ".unit-icon__tag-initial{fill:currentColor;font-family:ui-monospace,monospace;font-weight:500}",
              *powers.map do |power|
                owned = ".supply-center-icon--#{power}"
                "#{owned} .supply-center-icon__disk,#{owned} .supply-center-icon__edge{fill:#{@colors.fetch("power-#{power}")}}" \
                  "#{owned} .supply-center-icon__center{fill:#{white}}"
              end ]
    "<style>#{rules.join}</style>"
  end

  def group(name, marks) = %(<g class="#{name}">#{marks.join}</g>)

  # The icon, drawn for this many pixels, centered on a spot at the spot's size. Every value comes from the engine's closed
  # lists of powers and provinces, so none needs escaping.
  def placed(name, spot, pixels, drawing, data)
    x, y = [ spot.x, spot.y ].map { |value| (value - (spot.size / 2)).round(2) }
    attributes = data.map { |key, value| %( data-#{key}="#{value}") }.join
    %(<g class="#{name}"#{attributes} transform="translate(#{x} #{y}) scale(#{(spot.size / pixels).round(5)})">#{drawing}</g>)
  end

  def center_marks(held)
    owned = owners
    RulesEngine.supply_centers.map do |center|
      owner = owned[center]
      drawing = supply_center_icon(owner, size: CENTER_PIXELS, decorative: true)
      placed("map-center", @layout.marker(center, held: held.include?(center)), CENTER_PIXELS, drawing, center: center, power: owner || "unowned")
    end
  end

  # The name of the place a unit stands on: its province, or its province and coast.
  def place_of(unit) = [ unit.location.province, unit.location.coast ].compact.join("-")

  def unit_mark(unit, spot)
    power = unit.power.to_s
    type = unit.type.to_s
    placed("map-unit", spot, UNIT_PIXELS, unit_icon(power, type, size: UNIT_PIXELS, decorative: true),
           province: unit.location.province, power: power, type: type)
  end

  # Each dislodged unit stands beside the unit now in its province, or beside its own place when the province is empty. The
  # marks come last, over everything, each ring under its own unit, whose corners reach past it.
  def dislodged_marks
    standing = position.units.index_by { |unit| unit.location.province }
    marks = position.dislodged_units.map(&:unit).map do |unit|
      spot = @layout.dislodged(place_of(standing.fetch(unit.location.province, unit)))
      x, y = [ spot.x, spot.y ].map { _1.round(2) }
      radius, line, dash, gap = [ Layout::RING, RING_LINE, RING_DASH, RING_GAP ].map { (_1 * spot.size).round(2) }
      %(<circle class="map-dislodged__ring" cx="#{x}" cy="#{y}" r="#{radius}" fill="none" stroke="#{@colors.fetch('danger')}" ) +
        %(stroke-width="#{line}" stroke-dasharray="#{dash} #{gap}"/>) + unit_mark(unit, spot)
    end
    group("map-dislodged", marks)
  end
end
