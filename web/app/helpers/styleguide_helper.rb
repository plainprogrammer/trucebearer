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

  # Plain stand-ins for the history's partials: a phase and an entry of the shape the event log reads, never a record.
  SamplePhase = Struct.new(:number, :title, :revealed_at, :open) do
    def open? = open
  end
  SampleEntry = Struct.new(:kind, :created_at, :seat, :detail, :discarded, :revealed_at, :phase, :ordinal, :id, keyword_init: true)
  SampleSeat = Struct.new(:power)

  def sample_history_phases
    @sample_history_phases ||= [
      SamplePhase.new(2, "Spring 1902 \u00B7 Movement", Time.utc(2026, 11, 21, 21, 30), false),
      SamplePhase.new(1, "Fall 1901 \u00B7 Retreat", Time.utc(2026, 11, 21, 21, 10), false)
    ]
  end

  # A step-in, a reissue and a board change on a phase, then a reopening of it that removed a phase holding a step-in and a board change.
  def sample_history_entries(phase)
    at = ->(minute) { Time.utc(2026, 11, 21, 20, minute) }
    removed = { "phase" => { "number" => phase.number + 1, "title" => "Fall 1902 \u00B7 Movement" }, "seat_reissues" => [],
                "step_ins" => [ { "power" => "england", "at" => at.call(41).iso8601 } ],
                "board_changes" => [ { "detail" => { "action" => "owner_set", "center" => "bel", "to" => "germany" }, "at" => at.call(43).iso8601 } ] }
    [
      SampleEntry.new(kind: :step_in, created_at: at.call(30), seat: SampleSeat.new("england"), phase: phase, id: 1),
      SampleEntry.new(kind: :reissue, created_at: at.call(32), seat: SampleSeat.new("france"), phase: phase, id: 2),
      SampleEntry.new(kind: :position_edit, created_at: at.call(35), detail: { "action" => "owner_set", "center" => "bel", "to" => "germany" }, phase: phase, id: 3),
      SampleEntry.new(kind: :reopening, created_at: at.call(47), discarded: removed, revealed_at: at.call(25), phase: phase, ordinal: 1, id: 4)
    ]
  end

  # The timeline's items: the older phase carries a step-in and a reissue, the newer one a reopening, as a seat reads it.
  def sample_history_items
    newer, older = sample_history_phases
    [ GameHistory::Item.new(phase: newer, entries: sample_history_entries(newer).last(1)), GameHistory::Item.new(phase: older, entries: sample_history_entries(older).first(2)) ]
  end

  # Final standings as Game#standings gives them: most centers first; the last power holds nothing and reads Out.
  def sample_standings_game
    rows = { "germany" => [ 9, 8 ], "england" => [ 6, 6 ], "france" => [ 5, 5 ], "italy" => [ 4, 4 ], "russia" => [ 3, 2 ], "austria" => [ 1, 1 ], "turkey" => [ 0, 0 ] }
    standings = rows.map { |power, (centers, units)| Game::Standing.new(power: power, centers: centers, units: units) }
    Struct.new(:standings).new(standings)
  end

  UNIT_SIZES = [ 20, 32, 48 ].freeze
  UNIT_TYPES = %w[army fleet].freeze
  TYPE_STEPS = %w[sm base lg xl 2xl].freeze
  SPACE_STEPS = (1..8).to_a.freeze
  POWER_IDS = PowerBadgeHelper::POWER_NAMES.keys.freeze
  # The glyph section's groups, in the order the design system names them; each file is read from the glyph helper's own table.
  GLYPH_GROUPS = {
    "Outcome" => %w[succeeded bounced cut dislodged], "Seat state" => %w[submitted not_submitted absent],
    "Banner" => %w[info warning error], "Chrome" => %w[back chevron host history]
  }.freeze

  # Stand-ins for the game and phase the order screen's partials build their links from.
  SAMPLE_GAME = Struct.new(:public_id).new("sample").freeze
  SAMPLE_PHASE = Struct.new(:number).new(1).freeze
  # The board check and the drift flag, with no database: a flag is the few fields the two partials read.
  SAMPLE_FLAG = Struct.new(:created_at, :cleared_at, :cleared_by, :note, :power, :id)
  SAMPLE_OPEN_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), nil, nil, "My fleet is in Gascony", "france", 1).freeze
  SAMPLE_BARE_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), nil, nil, nil, "france", 2).freeze
  SAMPLE_EDITED_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), Time.utc(2026, 12, 1, 20, 50), "edit", nil, "france", 3).freeze
  SAMPLE_DISMISSED_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), Time.utc(2026, 12, 1, 20, 50), "dismissed", nil, "france", 4).freeze
  # The game card's forms, with no database: a game that knows when it started and, for the last one, its name.
  SAMPLE_CARD_GAME = Struct.new(:created_at, :name).new(Time.utc(2026, 11, 21, 12), nil).freeze
  SAMPLE_NAMED_CARD_GAME = Struct.new(:created_at, :name).new(Time.utc(2026, 11, 21, 12), "Friday group").freeze
  SAMPLE_ENTRIES = [
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: "england", host: false, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: "germany", host: true, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: nil, host: true, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_NAMED_CARD_GAME, phase: nil, power: "france", host: false, href: "#"),
    ResumableGames::Entry.new(game: SAMPLE_CARD_GAME, phase: nil, power: nil, host: false, href: "#", claim: true)
  ].freeze

  # A dislodged Austrian army in Vienna, driven out by a German army that came from Bohemia, and a Russian position in the
  # adjustment phase with three builds due. Both are written in the hash form, so the style guide builds them with no database and no gem class.
  def sample_retreat_position
    @sample_retreat_position ||= RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "retreat",
      "units" => [ sample_unit_hash("germany", "army", "vie") ], "ownership" => {}, "standoffs" => [],
      "dislodged_units" => [ { "unit" => sample_unit_hash("austria", "army", "vie"), "attacker_from" => "boh", "by_convoy" => false } ]
    )
  end

  def sample_retreat_unit = sample_retreat_position.dislodged_units.first.unit

  # The dislodged army's one step: Disband, then where it can go.
  def sample_retreat_step = OrderChoices.new(sample_retreat_position, sample_retreat_unit, ordered: false).step({})

  # An English army in London with a French fleet in the North Sea, so its first step has a "by convoy" row.
  def sample_convoy_position
    @sample_convoy_position ||= RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "movement",
      "units" => [ sample_unit_hash("england", "army", "lon"), sample_unit_hash("france", "fleet", "nth") ],
      "ownership" => {}, "standoffs" => [], "dislodged_units" => []
    )
  end

  def sample_convoy_unit = sample_convoy_position.units.find { |unit| unit.type == :army }

  def sample_first_step = OrderChoices.new(sample_convoy_position, sample_convoy_unit, ordered: true).step({})

  # A sample's choice is a link that leads nowhere.
  def sample_control = ->(choice, css) { link_to("#sg-picker", class: css) { render("order_pickers/choice", choice: choice) } }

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

  # Made-up result groups for the style guide's Results section: a player group and a reading group between them
  # showing every tag. The partials take the presenter's own value types.
  def sample_result_groups
    order = ->(type, power, at, **rest) { { "format" => 1, "type" => type, "power" => power, "at" => at }.merge(rest.transform_keys(&:to_s)) }
    move = ->(power, at, to) { order.call("move", power, at, destination: { "province" => to, "coast" => nil }) }
    unit = ->(type) { PhaseResults::UnitRef.new(type: type) }
    row = lambda do |order_hash, type, result, submitted: true, dislodged: false, voided: false|
      PhaseResults::Row.new(order: order_hash, power: order_hash["power"], province: order_hash["at"], unit: type && unit.call(type),
                            result: result, submitted: submitted, dislodged: dislodged, voided: voided)
    end
    player = PhaseResults::Group.new(power: "england", rows: [
      row.call(move.call("england", "lon", "nth"), :fleet, "succeeded"),
      row.call(move.call("england", "lvp", "yor"), :army, "bounced"),
      row.call(order.call("support_hold", "england", "edi", target: "lvp"), :fleet, "given"),
      row.call(order.call("hold", "england", "wal"), :army, "held", submitted: false),
      row.call(order.call("hold", "england", "yor"), :army, "held", submitted: false, voided: true)
    ])
    reading = PhaseResults::Group.new(power: "france", rows: [
      row.call(order.call("hold", "france", "par"), :army, "held", dislodged: true),
      row.call(order.call("convoy", "france", "bre", from: "par", to: "lon"), :fleet, "disrupted", dislodged: true),
      row.call(order.call("support_move", "france", "mar", from: "par", to: "bur"), :army, "cut"),
      row.call(order.call("move_via_convoy", "france", "gas", to: "nwy"), :army, "no_route"),
      row.call(order.call("convoy", "france", "mao", from: "bre", to: "spa"), :fleet, "unmatched"),
      row.call(move.call("france", "lon", "eng"), nil, "void"),
      row.call(order.call("hold", "france", "bur"), :army, "held", submitted: false, dislodged: true),
      row.call(order.call("hold", "france", "pic"), :army, "held", submitted: false, dislodged: true, voided: true)
    ])
    # A retreat that bounced, a build, and disbands nobody ordered (one of a unit with nowhere to go, one whose order was
    # void): the words of retreat and adjustment results. The view names the province with nowhere to go.
    outcomes = PhaseResults::Group.new(power: "russia", rows: [
      row.call(order.call("retreat", "russia", "war", destination: { "province" => "gal", "coast" => nil }), :army, "bounced"),
      row.call(order.call("build", "russia", "stp", unit_type: "fleet", coast: "sc"), nil, "succeeded"),
      row.call(order.call("disband", "russia", "sev"), :fleet, "disbanded", submitted: false),
      row.call(order.call("disband", "russia", "ukr"), :army, "disbanded", submitted: false),
      row.call(order.call("disband", "russia", "lvn"), :army, "disbanded", submitted: false, voided: true)
    ])
    [ player, reading, outcomes ]
  end
end
