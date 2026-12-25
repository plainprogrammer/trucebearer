# What one unit can be told to do, as the picker's steps. Every choice is made from RulesEngine.legal_orders;
# the model reads each order's hash form and names no gem class. step(draft) says which page the draft leads to, or nil when it names
# no legal choice (the caller sends the player back to step 1). A movement unit, a dislodged unit and a unit of an
# adjustment phase are read the same way: the position's phase says which steps there are.
class OrderChoices
  DRAFT_KEYS = %w[kind target to].freeze
  COAST_WORDS = { "nc" => "North coast", "sc" => "South coast", "ec" => "East coast" }.freeze

  # coast: the coast id of the fleet standing on the province, for the view to word beside it; nil for any other province.
  Trail = Data.define(:words, :province, :coast) do
    def initialize(coast: nil, **rest) = super
  end
  Choice = Data.define(:words, :province, :note, :draft, :save, :coast) do
    def initialize(coast: nil, **rest) = super
  end
  Step = Data.define(:title, :trail, :choices, :back)

  # What a walk to a destination shares between a move and a retreat: the draft's kind (and the back link), the order types whose
  # destination is listed, the step's title and the word of its trail.
  Flow = Data.define(:kind, :types, :title, :label)
  MOVE = Flow.new("move", %w[move move_via_convoy], "Move where?", "Move")
  RETREAT = Flow.new("retreat", %w[retreat], "Retreat where?", "Retreat")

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
    return action_step if draft.empty?
    return nil if @position.phase == :adjustment # a disband is one step: any draft names no legal choice
    return nil unless draft.keys.all? { |key| DRAFT_KEYS.include?(key) } && draft.values.all?(String)
    return retreat_step(draft) if @position.phase == :retreat

    case draft["kind"]
    when "move" then move_step(draft)
    when "support" then support_step(draft)
    when "convoy" then convoy_step(draft)
    end
  end

  private

  def of_type(*types) = @orders.select { |_, h| types.include?(h["type"]) }

  def save_of(order) = JSON.generate(order.to_h)

  # A step with nothing to choose is no step (a kind the unit has no orders for).
  def build(title, trail, choices, back) = (Step.new(title, trail, choices, back) if choices.any?)

  def action_step
    return retreat_action_step if @position.phase == :retreat
    return disband_step if @position.phase == :adjustment

    hold = @orders.find { |_, h| h["type"] == "hold" }.first
    choices = [ Choice.new("Hold", nil, nil, nil, save_of(hold)) ]
    { "move" => %w[move move_via_convoy], "support" => %w[support_hold support_move], "convoy" => %w[convoy] }.each do |kind, types|
      choices << Choice.new(kind.capitalize, nil, nil, { "kind" => kind }, nil) if of_type(*types).any?
    end
    choices << Choice.new("No order (holds)", nil, nil, nil, "") if @ordered
    Step.new("What should it do?", [], choices, nil)
  end

  # ---- Adjustment: the unit's Disband, and a way to take a saved one back. The gem lists that one order and no other.
  def disband_step
    disband = @orders.find { |_, h| h["type"] == "disband" }&.first
    return nil unless disband

    choices = [ Choice.new("Disband", nil, nil, nil, save_of(disband)) ]
    choices << Choice.new("No disband (keeps it)", nil, nil, nil, "") if @ordered
    Step.new("Disband this unit?", [], choices, nil)
  end

  # ---- Retreat: a dislodged unit's Disband (the gem lists it first), then "Retreat" and its destinations
  def retreat_action_step
    disband = @orders.find { |_, h| h["type"] == "disband" }.first
    choices = []
    choices << Choice.new("Retreat", nil, nil, { "kind" => "retreat" }, nil) if of_type("retreat").any?
    choices << Choice.new("Disband", nil, nil, nil, save_of(disband))
    choices << Choice.new("No order (disbands)", nil, nil, nil, "") if @ordered
    Step.new("What should it do?", [], choices, nil)
  end

  def retreat_step(draft)
    return nil unless draft["kind"] == "retreat"

    case draft.keys.sort
    when %w[kind] then destinations_step(RETREAT)
    when %w[kind to] then which_way_step(RETREAT, draft["to"])
    end
  end

  # ---- Move and retreat: orders grouped by destination province, in the order the gem lists them
  def destinations(flow) = of_type(*flow.types).group_by { |_, h| h["type"] == "move_via_convoy" ? h["to"] : h["destination"]["province"] }

  def move_step(draft)
    case draft.keys.sort
    when %w[kind] then destinations_step(MOVE)
    when %w[kind to] then which_way_step(MOVE, draft["to"])
    end
  end

  def destinations_step(flow)
    choices = destinations(flow).map do |province, entries|
      if entries.one?
        order, h = entries.first
        Choice.new(nil, province, move_note(province, h), nil, save_of(order))
      else
        Choice.new(nil, province, nil, { "kind" => flow.kind, "to" => province }, nil)
      end
    end
    build(flow.title, [ Trail.new(flow.label, nil) ], choices, {})
  end

  # "needs a convoy" for an army's plain move to a province it cannot walk to; the coast for a fleet's single-coast move or retreat.
  def move_note(province, hash)
    return COAST_WORDS.fetch(hash["destination"]["coast"]).downcase if %w[move retreat].include?(hash["type"]) && hash["destination"]["coast"]

    "needs a convoy" if @unit.type == :army && hash["type"] == "move" && !RulesEngine.army_adjacent?(@province, province)
  end

  def which_way_step(flow, province)
    entries = destinations(flow)[province]
    return nil unless entries && entries.size > 1

    choices = entries.map do |order, h|
      words = if h["type"] == "move_via_convoy" then "By convoy"
      elsif h["destination"]["coast"] then "#{COAST_WORDS.fetch(h["destination"]["coast"])} (#{h["destination"]["coast"].upcase})"
      else "By land"
      end
      Choice.new(words, nil, nil, nil, save_of(order))
    end
    title = entries.any? { |_, h| h["type"] == "move_via_convoy" } ? "How does it get there?" : "Which coast?"
    build(title, [ Trail.new("#{flow.label} to", province) ], choices, { "kind" => flow.kind })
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
      if h["type"] == "support_hold" && h["target"] == target then Choice.new("Hold in place", nil, nil, nil, save_of(order))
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
