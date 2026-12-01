module StyleguideHelper
  # The color tokens other than the power colors, in the order they are shown.
  COLOR_TOKENS = %w[
    page surface ice ice-pale steel text text-muted border link link-visited primary primary-pressed on-primary
    danger danger-pressed on-danger focus disabled-text disabled-fill on-power
  ].freeze

  # [foreground, background, minimum ratio] for the documented pairs other than the power pairs.
  PAIRS = [
    [ "text", "page", "4.5" ], [ "text", "surface", "4.5" ], [ "text", "ice", "4.5" ], [ "text", "ice-pale", "4.5" ],
    [ "text-muted", "page", "4.5" ], [ "text-muted", "surface", "4.5" ], [ "text-muted", "ice-pale", "4.5" ],
    [ "link", "page", "4.5" ], [ "link", "surface", "4.5" ],
    [ "link-visited", "page", "4.5" ], [ "link-visited", "surface", "4.5" ],
    [ "on-primary", "primary", "4.5" ], [ "on-primary", "primary-pressed", "4.5" ],
    [ "primary", "page", "3" ], [ "primary", "surface", "3" ],
    [ "primary-pressed", "page", "3" ], [ "primary-pressed", "surface", "3" ],
    [ "border", "page", "3" ], [ "border", "surface", "3" ],
    [ "danger", "page", "4.5" ], [ "danger", "surface", "4.5" ],
    [ "on-danger", "danger", "4.5" ], [ "on-danger", "danger-pressed", "4.5" ],
    [ "danger-pressed", "page", "3" ], [ "danger-pressed", "surface", "3" ],
    [ "focus", "page", "3" ], [ "focus", "surface", "3" ], [ "focus", "ice", "3" ],
    [ "steel", "page", "3" ], [ "steel", "surface", "3" ],
    [ "disabled-text", "disabled-fill", "3" ],
    [ "primary", "ice-pale", "3" ], [ "primary-pressed", "ice-pale", "3" ], [ "border", "ice-pale", "3" ],
    [ "danger", "ice-pale", "3" ], [ "danger-pressed", "ice-pale", "3" ], [ "focus", "ice-pale", "3" ],
    [ "link", "ice-pale", "4.5" ], [ "link-visited", "ice-pale", "4.5" ]
  ].freeze

  UNIT_SIZES = [ 20, 32, 48 ].freeze
  UNIT_TYPES = %w[army fleet].freeze
  TYPE_STEPS = %w[sm base lg xl 2xl].freeze
  SPACE_STEPS = (1..8).to_a.freeze
  POWER_IDS = PowerBadgeHelper::POWER_NAMES.keys.freeze
  # The glyph section's groups, in the order the design system names them (spec 082 D9); each file is read from the glyph helper's own table.
  GLYPH_GROUPS = {
    "Outcome" => %w[succeeded bounced cut dislodged], "Seat state" => %w[submitted not_submitted absent],
    "Banner" => %w[info warning error], "Chrome" => %w[back chevron host history]
  }.freeze

  # Stand-ins for the game and phase the order screen's partials build their links from (spec 023).
  SAMPLE_GAME = Struct.new(:public_id).new("sample").freeze
  SAMPLE_PHASE = Struct.new(:number).new(1).freeze
  # The board check and the drift flag (spec 049), with no database: a flag is the few fields the two partials read.
  SAMPLE_FLAG = Struct.new(:created_at, :cleared_at, :cleared_by, :note, :power, :id)
  SAMPLE_OPEN_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), nil, nil, "My fleet is in Gascony", "france", 1).freeze
  SAMPLE_BARE_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), nil, nil, nil, "france", 2).freeze
  SAMPLE_EDITED_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), Time.utc(2026, 12, 1, 20, 50), "edit", nil, "france", 3).freeze
  SAMPLE_DISMISSED_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), Time.utc(2026, 12, 1, 20, 50), "dismissed", nil, "france", 4).freeze
  # The game card's forms (spec 028 D3, spec 121), with no database: a game that knows when it started and, for the last one, its name.
  SAMPLE_CARD_GAME = Struct.new(:created_at, :name).new(Time.utc(2026, 11, 21, 12), nil).freeze
  SAMPLE_NAMED_CARD_GAME = Struct.new(:created_at, :name).new(Time.utc(2026, 11, 21, 12), "Friday group").freeze
  SAMPLE_ENTRIES = [
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: "england", host: false, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: "germany", host: true, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: nil, host: true, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_NAMED_CARD_GAME, phase: nil, power: "france", host: false, href: "#")
  ].freeze

  # A dislodged Austrian army in Vienna, driven out by a German army that came from Bohemia (spec 046 AC-8.1), and a Russian position in the
  # adjustment phase with three builds due. Both are written in the hash form, so the style guide builds them with no database and no gem class.
  def sample_retreat_position
    @sample_retreat_position ||= RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "retreat",
      "units" => [ sample_unit_hash("germany", "army", "vie") ], "ownership" => {}, "standoffs" => [],
      "dislodged_units" => [ { "unit" => sample_unit_hash("austria", "army", "vie"), "attacker_from" => "boh", "by_convoy" => false } ]
    )
  end

  def sample_retreat_unit = sample_retreat_position.dislodged_units.first.unit

  # The retreat picker's second step: where the dislodged army can go.
  def sample_retreat_step = OrderChoices.new(sample_retreat_position, sample_retreat_unit, ordered: false).step("kind" => "retreat")

  def sample_adjustment_position
    @sample_adjustment_position ||= RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "fall", "year" => 1901, "phase" => "adjustment",
      "units" => [ sample_unit_hash("russia", "army", "mos") ], "standoffs" => [], "dislodged_units" => [],
      "ownership" => %w[mos stp war sev].to_h { |center| [ center, "russia" ] }
    )
  end

  # The one step of building on a home center, with the army and both coasts of Saint Petersburg on offer.
  def sample_build_step = BuildChoices.new(sample_adjustment_position, "russia", "stp", ordered: false).step({})

  def sample_unit_hash(power, type, province) = { "power" => power, "type" => type, "location" => { "province" => province, "coast" => nil } }

  # Made-up result groups for the style guide's Results section (spec 025 AC-8.1): a player group and a reading group between them
  # showing every tag. The partials take the presenter's own value types.
  def sample_result_groups
    order = ->(type, power, at, **rest) { { "format" => 1, "type" => type, "power" => power, "at" => at }.merge(rest.transform_keys(&:to_s)) }
    move = ->(power, at, to) { order.call("move", power, at, destination: { "province" => to, "coast" => nil }) }
    unit = ->(type) { PhaseResults::UnitRef.new(type: type) }
    row = lambda do |order_hash, type, result, submitted: true, dislodged: false|
      PhaseResults::Row.new(order: order_hash, power: order_hash["power"], province: order_hash["at"], unit: type && unit.call(type),
                            result: result, submitted: submitted, dislodged: dislodged)
    end
    player = PhaseResults::Group.new(power: "england", rows: [
      row.call(move.call("england", "lon", "nth"), :fleet, "succeeded"),
      row.call(move.call("england", "lvp", "yor"), :army, "bounced"),
      row.call(order.call("support_hold", "england", "edi", target: "lvp"), :fleet, "given"),
      row.call(order.call("hold", "england", "wal"), :army, "held", submitted: false)
    ])
    reading = PhaseResults::Group.new(power: "france", rows: [
      row.call(order.call("hold", "france", "par"), :army, "held", dislodged: true),
      row.call(order.call("convoy", "france", "bre", from: "par", to: "lon"), :fleet, "disrupted", dislodged: true),
      row.call(order.call("support_move", "france", "mar", from: "par", to: "bur"), :army, "cut"),
      row.call(order.call("move_via_convoy", "france", "gas", to: "nwy"), :army, "no_route"),
      row.call(order.call("convoy", "france", "mao", from: "bre", to: "spa"), :fleet, "unmatched"),
      row.call(move.call("france", "lon", "eng"), nil, "void")
    ])
    # A retreat that bounced, a build, and a disband nobody ordered: the words of retreat and adjustment results (spec 046 D12).
    outcomes = PhaseResults::Group.new(power: "russia", rows: [
      row.call(order.call("retreat", "russia", "war", destination: { "province" => "gal", "coast" => nil }), :army, "bounced"),
      row.call(order.call("build", "russia", "stp", unit_type: "fleet", coast: "sc"), nil, "succeeded"),
      row.call(order.call("disband", "russia", "sev"), :fleet, "disbanded", submitted: false)
    ])
    [ player, reading, outcomes ]
  end
end
