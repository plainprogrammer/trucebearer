# What one unit can be told to do, as the picker's steps (docs/behavior/orders.md, "Order pickers"). Every choice is made from
# RulesEngine.legal_orders; the model reads each order's hash form and names no gem class. step(draft) says which page the draft
# leads to, or nil when it names no legal choice (the caller sends the player back to the first screen). A movement unit, a
# dislodged unit and a unit of an adjustment phase are read the same way: the position's phase says what there is.
class OrderChoices
  DRAFT_KEYS = %w[kind target].freeze
  COAST_WORDS = { "nc" => "North coast", "sc" => "South coast", "ec" => "East coast" }.freeze
  CONVOY_NOTE = "another power's fleet"

  # coast: the coast id of the fleet standing on the province, for the view to word beside it; nil for any other province.
  Trail = Data.define(:words, :province, :coast) do
    def initialize(coast: nil, **rest) = super
  end
  # suffix: words after the place ("by convoy"). A choice saves (save) or leads to the next step (draft).
  Choice = Data.define(:words, :province, :note, :draft, :save, :coast, :suffix) do
    def initialize(coast: nil, suffix: nil, **rest) = super
  end
  # A list of rows, under a heading when the step has more than one kind of row.
  Part = Data.define(:heading, :choices)
  # actions: the buttons above the list. undo: "No order", kept apart from them.
  Step = Data.define(:title, :trail, :actions, :undo, :parts, :back) do
    def initialize(actions: [], undo: nil, **rest) = super

    # Every choice on the page, in the order it is drawn.
    def choices = actions + [ undo ].compact + parts.flat_map(&:choices)
  end

  # ordered: whether the seat has a saved order for this unit (it decides whether "No order (holds)" is offered).
  def initialize(position, unit, ordered:)
    @position = position
    @unit = unit
    @province = unit.location.province.to_s
    @ordered = ordered
    @orders = RulesEngine.legal_orders(position, unit).map { |order| [ order, order.to_h ] }
  end

  # draft: a Hash of Strings. Returns a Step, or nil.
  def step(draft)
    return first_step if draft.empty?
    return nil unless @position.phase == :movement # a retreat and a disband are one step: any draft names no legal choice
    return nil unless draft.keys.all? { |key| DRAFT_KEYS.include?(key) } && draft.values.all?(String)

    case draft["kind"]
    when "support" then support_step(draft)
    when "convoy" then convoy_step(draft)
    end
  end

  private

  def of_type(*types) = @orders.select { |_, h| types.include?(h["type"]) }

  def save_of(order) = JSON.generate(order.to_h)

  def action(words, draft: nil, save: nil) = Choice.new(words, nil, nil, draft, save)

  # A step with nothing to choose is no step (a kind the unit has no orders for).
  def build(title, trail, choices, back)
    Step.new(title: title, trail: trail, parts: [ Part.new(nil, choices) ], back: back) if choices.any?
  end

  # The first screen: what the unit can be told to do, and every place it can go.
  def first_step
    case @position.phase
    when :retreat then retreat_step
    when :adjustment then disband_step
    else movement_step
    end
  end

  def movement_step
    actions = [ action("Hold", save: save_of(of_type("hold").first.first)) ]
    { "support" => %w[support_hold support_move], "convoy" => %w[convoy] }.each do |kind, types|
      actions << action(kind.capitalize, draft: { "kind" => kind }) if of_type(*types).any?
    end
    walk, sea = destinations("move", "move_via_convoy").partition { |province, _| walkable?(province) }
    places_step(actions, "No order (holds)", [ part("Move to", walk), part("Needs a convoy", sea) ])
  end

  def retreat_step
    actions = [ action("Disband", save: save_of(of_type("disband").first.first)) ]
    places_step(actions, "No order (disbands)", [ part("Retreat to", destinations("retreat")) ])
  end

  def places_step(actions, undo_words, parts)
    undo = action(undo_words, save: "") if @ordered
    Step.new(title: "What should it do?", trail: [], actions: actions, undo: undo, parts: parts.compact, back: nil)
  end

  # ---- Adjustment: the unit's Disband, and a way to take a saved one back. The gem lists that one order and no other.
  def disband_step
    disband = of_type("disband").first&.first
    return nil unless disband

    choices = [ action("Disband", save: save_of(disband)) ]
    choices << action("No disband (keeps it)", save: "") if @ordered
    build("Disband this unit?", [], choices, nil)
  end

  # ---- Move and retreat: orders grouped by destination province, in the order the gem lists them
  def destinations(*types) = of_type(*types).group_by { |_, h| h["type"] == "move_via_convoy" ? h["to"] : h["destination"]["province"] }

  # A fleet walks to every place it can reach in one order; an army also reaches places only a convoy can.
  def walkable?(province) = @unit.type != :army || RulesEngine.army_adjacent?(@province, province)

  # A row for each order of each destination: its coasts, or the plain move and then "by convoy" where that one matters.
  def part(heading, destinations)
    rows = destinations.flat_map do |province, entries|
      plain, convoy = entries.partition { |_, h| h["type"] != "move_via_convoy" }
      plain.map { |order, h| place(province, order, coast: h["destination"]["coast"]) } +
        convoy.select { carried_by_others.include?(province) }.map { |order, _| place(province, order, suffix: "by convoy", note: CONVOY_NOTE) }
    end
    Part.new(heading, rows) if rows.any?
  end

  def place(province, order, note: nil, coast: nil, suffix: nil) = Choice.new(nil, province, note, nil, save_of(order), coast, suffix)

  # Where other powers' fleets could carry the army with none of its own power's on the board. Anywhere else a move "by convoy"
  # does what the plain move does, or has no route (docs/behavior/orders.md, "Order pickers"). It reads the position only, never
  # an order, so the page gives nothing away.
  def carried_by_others
    @carried_by_others ||= begin
      own = @position.units.select { |u| u.type == :fleet && u.power == @unit.power }
      without = own.reduce(@position) { |position, fleet| RulesEngine.remove_unit(position, province: fleet.location.province.to_s) }
      RulesEngine.legal_orders(without, @unit).map(&:to_h).filter_map { |h| h["to"] if h["type"] == "move_via_convoy" }
    end
  end

  # ---- Support: the supported unit, then "Hold in place" or a destination
  def supports = of_type("support_hold", "support_move")

  def supported_provinces = supports.map { |_, h| h["type"] == "support_hold" ? h["target"] : h["from"] }.uniq

  def support_step(draft)
    case draft.keys.sort
    when %w[kind] then build("Support which unit?", [ Trail.new("Support", nil) ], unit_choices("support", supported_provinces), {})
    when %w[kind target] then support_how_step(draft["target"])
    end
  end

  def support_how_step(target)
    return nil unless supported_provinces.include?(target)

    choices = supports.filter_map do |order, h|
      if h["type"] == "support_hold" && h["target"] == target then action("Hold in place", save: save_of(order))
      elsif h["type"] == "support_move" && h["from"] == target then Choice.new("Move to", h["to"], nil, nil, save_of(order))
      end
    end
    build("Support it how?", [ Trail.new("Support", nil), unit_trail(target) ], choices, { "kind" => "support" })
  end

  # ---- Convoy: the army, then its destination
  def convoys = of_type("convoy")

  def convoyed_provinces = convoys.map { |_, h| h["from"] }.uniq

  def convoy_step(draft)
    case draft.keys.sort
    when %w[kind] then build("Convoy which army?", [ Trail.new("Convoy", nil) ], unit_choices("convoy", convoyed_provinces), {})
    when %w[kind target] then convoy_where_step(draft["target"])
    end
  end

  def convoy_where_step(target)
    return nil unless convoyed_provinces.include?(target)

    choices = convoys.filter_map { |order, h| Choice.new("To", h["to"], nil, nil, save_of(order)) if h["from"] == target }
    build("Convoy it where?", [ Trail.new("Convoy", nil), unit_trail(target) ], choices, { "kind" => "convoy" })
  end

  # ---- Units standing on the board: public, from the position
  def unit_at(province) = @position.units.find { |u| u.location.province.to_s == province }

  def unit_choices(kind, provinces)
    provinces.map do |province|
      unit = unit_at(province)
      Choice.new("#{unit.type.to_s.capitalize} in", province, power_name(unit.power), { "kind" => kind, "target" => province }, nil, coast_of(unit))
    end
  end

  def unit_trail(province)
    unit = unit_at(province)
    Trail.new("#{unit.type.to_s.capitalize} in", province, coast_of(unit))
  end

  def coast_of(unit) = unit.location.coast&.to_s

  def power_name(id) = RulesEngine.powers.find { |power| power.id.to_s == id.to_s }.name
end
