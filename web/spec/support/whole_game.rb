# A scripted game for the whole-game system specs: each phase's orders, as short text for each power, and a resolver that turns
# each line into exactly one of the rules engine's legal orders for the position, so a line that has become illegal fails loudly
# before any browser taps it. Every line is entered through the order pickers by the seat that owns it
# (docs/behavior/orders.md, "Order pickers").
#
# The order text, one unit's order to a line, with provinces as the gem's ids:
#   "A vie-gal"            a move (a coast as "F rum-bul/ec", a fleet on a coast as "F stp/sc-bot")
#   "A apu-tun"        a move via convoy
#   "A ven H"              a hold, picked on the action step
#   "A ser S F rum-bul"    a support to move;  "A ser S A gal" a support to hold
#   "F ion C A apu-tun"    a convoy
#   "A bul R con"          a retreat;  "A bul D" a disband, in a retreat or an adjustment phase
#   "build A vie"          a build (a fleet on a coast as "build F stp/sc")
# A power with no line for a phase still submits, so every unit it has holds.
module WholeGame
  Step = Struct.new(:kind, :text, :order, :unit, :target, :destination, :coast, :via, :from_coast, keyword_init: true)

  POWERS = %w[austria england france germany italy russia turkey].freeze
  HOST = "england".freeze

  # Two game years, played to a draw: a convoy, a supported attack that dislodges a Turkish army, its retreat, builds after
  # the first fall, and in the second fall the loss of a Turkish home center, so Turkey owes a disband.
  DRAW_GAME = [
    { title: "Spring 1901 · Movement", orders: {
      "austria" => [ "A vie-gal", "A bud-ser", "F tri-alb" ],
      "england" => [ "F lon-nth", "F edi-nwg", "A lvp-yor" ],
      "france" => [ "F bre-mao", "A par-bur", "A mar-spa" ],
      "germany" => [ "F kie-den", "A ber-kie", "A mun-ruh" ],
      "italy" => [ "F nap-ion", "A rom-apu", "A ven H" ],
      "russia" => [ "A war-ukr", "F sev-rum", "A mos-sev", "F stp/sc-bot" ],
      "turkey" => [ "F ank-bla", "A con-bul", "A smy-arm" ]
    } },
    { title: "Fall 1901 · Movement", orders: {
      "austria" => [ "A ser S F rum-bul", "F alb-gre" ],
      "england" => [ "F nwg-nwy" ],
      "france" => [ "F mao-por" ],
      "germany" => [ "A kie-hol" ],
      "italy" => [ "F ion C A apu-tun", "A apu-tun" ],
      "russia" => [ "F rum-bul/ec", "A ukr-rum", "F bot-swe" ],
      "turkey" => [ "A bul H" ]
    } },
    { title: "Fall 1901 · Retreat", orders: {
      "turkey" => [ "A bul R con" ]
    } },
    { title: "Fall 1901 · Adjustment", orders: {
      "austria" => [ "build A vie", "build F tri" ],
      "england" => [ "build F lon" ],
      "france" => [ "build A par" ],
      "germany" => [ "build F kie" ], # one of two: the other is waived
      "italy" => [ "build A rom" ],
      "russia" => [ "build A mos", "build F stp/nc" ] # two of three
    } },
    { title: "Spring 1902 · Movement", orders: {
      "turkey" => [ "A con-smy" ],
      "russia" => [ "A sev-arm" ],
      "germany" => [ "A ruh S A hol" ]
    } },
    { title: "Fall 1902 · Movement", orders: {
      "russia" => [ "F bul/ec-con" ]
    } },
    { title: "Fall 1902 · Adjustment", orders: {
      "turkey" => [ "A arm D" ]
    } }
  ].freeze

  # Resolves one line against a position into the gem's order hash, or raises with the line and what was legal.
  def resolve_order(position, power, text)
    step = parse_line(text)
    candidates = legal_for(position, power, step)
    matches = candidates.map(&:to_h).select { |hash| matches?(hash, step) }
    raise ArgumentError, "#{power}: #{text.inspect} is not one legal order (#{matches.size} match)" unless matches.size == 1

    matches.first
  end

  # from_coast is the coast the ordering unit is on, which its row and picker name.
  def parse_line(text) = shape_of(text).tap { |step| step.from_coast = text[/\A[AF] \w+\/(\w+)/, 1] }

  private

  def shape_of(text)
    case text
    when /\Abuild ([AF]) (\w+)(?:\/(\w+))?\z/
      Step.new(kind: :build, text: text, unit: unit_type(Regexp.last_match(1)), destination: Regexp.last_match(2), coast: Regexp.last_match(3))
    when /\A([AF]) (\w+)(?:\/\w+)? H\z/ then Step.new(kind: :hold, text: text, unit: unit_type(Regexp.last_match(1)), order: Regexp.last_match(2))
    when /\A([AF]) (\w+)(?:\/\w+)? D\z/ then Step.new(kind: :disband, text: text, unit: unit_type(Regexp.last_match(1)), order: Regexp.last_match(2))
    when /\A([AF]) (\w+)(?:\/\w+)? R (\w+)(?:\/(\w+))?\z/
      Step.new(kind: :retreat, text: text, unit: unit_type(Regexp.last_match(1)), order: Regexp.last_match(2),
               destination: Regexp.last_match(3), coast: Regexp.last_match(4))
    when /\A([AF]) (\w+)(?:\/\w+)? S ([AF]) (\w+)(?:-(\w+))?\z/
      Step.new(kind: :support, text: text, unit: unit_type(Regexp.last_match(1)), order: Regexp.last_match(2),
               target: [ unit_type(Regexp.last_match(3)), Regexp.last_match(4) ], destination: Regexp.last_match(5))
    when /\A([AF]) (\w+)(?:\/\w+)? C A (\w+)-(\w+)\z/
      Step.new(kind: :convoy, text: text, unit: unit_type(Regexp.last_match(1)), order: Regexp.last_match(2),
               target: [ "army", Regexp.last_match(3) ], destination: Regexp.last_match(4))
    when /\A([AF]) (\w+)(?:\/\w+)?-(\w+)(?:\/(\w+))?( via)?\z/
      Step.new(kind: :move, text: text, unit: unit_type(Regexp.last_match(1)), order: Regexp.last_match(2),
               destination: Regexp.last_match(3), coast: Regexp.last_match(4), via: !Regexp.last_match(5).nil?)
    else raise ArgumentError, "can't read the order line #{text.inspect}"
    end
  end

  def unit_type(letter) = letter == "A" ? "army" : "fleet"

  def legal_for(position, power, step)
    return RulesEngine.legal_builds(position, power) if step.kind == :build

    pool = position.phase == :retreat ? position.dislodged_units.map(&:unit) : position.units
    unit = pool.find { |u| u.power.to_s == power && u.location.province.to_s == step.order && u.type.to_s == step.unit }
    raise ArgumentError, "#{power}: no #{step.unit} at #{step.order} for #{step.text.inspect}" unless unit
    unless unit.location.coast&.to_s == step.from_coast
      raise ArgumentError, "#{power}: the #{step.unit} at #{step.order} is on coast #{unit.location.coast.inspect}, not as #{step.text.inspect} says"
    end

    RulesEngine.legal_orders(position, unit)
  end

  def matches?(hash, step)
    case step.kind
    when :build then hash["type"] == "build" && hash["at"] == step.destination && hash["unit_type"].to_s == step.unit && coast_of(hash) == step.coast
    when :hold then hash["type"] == "hold"
    when :disband then hash["type"] == "disband"
    when :retreat then hash["type"] == "retreat" && dest(hash) == [ step.destination, step.coast ]
    when :move then hash["type"] == (step.via ? "move_via_convoy" : "move") && dest(hash) == [ step.destination, step.coast ]
    when :support
      if step.destination
        hash["type"] == "support_move" && hash["from"] == step.target.last && hash["to"] == step.destination
      else
        hash["type"] == "support_hold" && hash["target"] == step.target.last
      end
    when :convoy then hash["type"] == "convoy" && hash["from"] == step.target.last && hash["to"] == step.destination
    end
  end

  def dest(hash) = [ hash.dig("destination", "province"), hash.dig("destination", "coast") ]

  def coast_of(hash) = hash["coast"] || hash.dig("location", "coast")
end
