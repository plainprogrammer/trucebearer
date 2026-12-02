# Public interface

This file is the contract between the gem and anything that uses it, including the Trucebearer web app. Whatever is described here, callers may rely on. Whatever isn't described here is internal and may change in any release.

Everything that crosses the boundary, in either direction, is an immutable value object. Every value object except `TA::AdjustmentCount` has a hash form, which can be saved as JSON and rebuilt into an equal object later; `TA::AdjustmentCount` is a query result with no hash form by design (see [Adjustments](#adjustments)). The ones the app stores also carry a `format` version (see [Value objects](#value-objects)). The map is an exception of another kind: it is queried, never stored (see [Map](#map)).

The examples in this file use these abbreviations:

```ruby
TA = Trucebearer::Adjudicator
L  = TA::Location
O  = TA::Order
```

How this document may change is set out in [Change rules](#change-rules).

Every entry point is a pure function: it keeps no state, changes none of its arguments, and gives equal results for equal arguments. The signatures, the types of the parameters and results, and the conditions that raise are tagged in the source and built with `bundle exec yard doc` (the output is never committed); this document keeps the behavior, the hash forms and the rules, and the source's `@raise` tags give only the condition that raises.

## Releases

Each section below arrives in the release shown here. Before 1.0, any minor version (0.x.0) may change the interface. A patch version (0.x.y) never does.

| Section | Release |
|---|---|
| Identifiers | 0.1.0 |
| Map | 0.1.0 |
| Value objects: all but those named below | 0.1.0 |
| Value objects: `Outcome` and `Adjudication` | 0.2.0 |
| Value objects: the `Retreat`, `Disband` and `Build` orders, `AdjustmentCount` and `NextPhase` | 0.3.0 |
| Checking an order | 0.1.0 |
| Legal orders | 0.1.0 |
| Checking an order and Legal orders: the retreat, disband and build orders, eight new rejection reasons and a wider `:wrong_phase` | 0.3.0 |
| Errors: all but adjudication and the entry points of 0.3.0 | 0.1.0 |
| Adjudicating a movement phase | 0.2.0 |
| Errors: adjudication | 0.2.0 |
| Errors: the entry points of 0.3.0 (`TA.retreat_options`, `TA.adjustment_counts`, `TA.capture_centers`, `TA.legal_builds`, `TA.next_phase`) | 0.3.0 |
| Convoy paradoxes: the outcomes of a flagged board are specified (Szykman's rule) | 0.3.0 |
| Retreats | 0.3.0 |
| Adjustments | 0.3.0 |
| The next phase, and `Map#victory_centers` | 0.3.0 |

## Identifiers

*Arrives in 0.1.0.*

Maps, powers, provinces, coasts, seasons, phases and unit types are all named by identifiers.

- **In Ruby**, an identifier is a lowercase `Symbol`, such as `:par`.
- **In the hash form**, it is the same text as a `String`, such as `"par"`. It survives a round trip through JSON unchanged.
- `new` accepts symbols only, and `from_h` accepts strings only. Anything else raises `TA::InvalidInput` (see [Errors](#errors)).
- The **map** identifier is the exception: it is the `String` `"classic"` both in Ruby and in the hash form.

| Kind | Identifiers |
|---|---|
| Map | `"classic"` |
| Powers | `:austria`, `:england`, `:france`, `:germany`, `:italy`, `:russia`, `:turkey` |
| Coasts | `:ec`, `:nc`, `:sc` |
| Seasons | `:spring`, `:fall` |
| Phases | `:movement`, `:retreat`, `:adjustment` |
| Unit types | `:army`, `:fleet` |

Three provinces have split coasts: `bul` has `:ec` and `:sc`, while `spa` and `stp` each have `:nc` and `:sc`. Every other province has none.

```ruby
TA::Map.classic.province(:stp).coasts     # => [:nc, :sc]
L.new(province: :stp, coast: :sc).to_h    # => {"province" => "stp", "coast" => "sc"}
L.new(province: "stp")                    # raises TA::InvalidInput (new takes symbols)
```

### Provinces

The classic map has the 75 provinces below, sorted by identifier. Each identifier is the game's standard three-letter abbreviation. "SC" marks a supply center, and "Home" names the power whose home center it is. The same lists are available from the map at run time (see [Map](#map)).

| Id | Name | Type | SC | Home |
|---|---|---|---|---|
| `adr` | Adriatic Sea | sea | | |
| `aeg` | Aegean Sea | sea | | |
| `alb` | Albania | coastal | | |
| `ank` | Ankara | coastal | SC | turkey |
| `apu` | Apulia | coastal | | |
| `arm` | Armenia | coastal | | |
| `bal` | Baltic Sea | sea | | |
| `bar` | Barents Sea | sea | | |
| `bel` | Belgium | coastal | SC | |
| `ber` | Berlin | coastal | SC | germany |
| `bla` | Black Sea | sea | | |
| `boh` | Bohemia | inland | | |
| `bot` | Gulf of Bothnia | sea | | |
| `bre` | Brest | coastal | SC | france |
| `bud` | Budapest | inland | SC | austria |
| `bul` | Bulgaria | coastal | SC | |
| `bur` | Burgundy | inland | | |
| `cly` | Clyde | coastal | | |
| `con` | Constantinople | coastal | SC | turkey |
| `den` | Denmark | coastal | SC | |
| `eas` | Eastern Mediterranean | sea | | |
| `edi` | Edinburgh | coastal | SC | england |
| `eng` | English Channel | sea | | |
| `fin` | Finland | coastal | | |
| `gal` | Galicia | inland | | |
| `gas` | Gascony | coastal | | |
| `gol` | Gulf of Lyon | sea | | |
| `gre` | Greece | coastal | SC | |
| `hel` | Helgoland Bight | sea | | |
| `hol` | Holland | coastal | SC | |
| `ion` | Ionian Sea | sea | | |
| `iri` | Irish Sea | sea | | |
| `kie` | Kiel | coastal | SC | germany |
| `lon` | London | coastal | SC | england |
| `lvn` | Livonia | coastal | | |
| `lvp` | Liverpool | coastal | SC | england |
| `mao` | Mid-Atlantic Ocean | sea | | |
| `mar` | Marseilles | coastal | SC | france |
| `mos` | Moscow | inland | SC | russia |
| `mun` | Munich | inland | SC | germany |
| `naf` | North Africa | coastal | | |
| `nao` | North Atlantic Ocean | sea | | |
| `nap` | Naples | coastal | SC | italy |
| `nth` | North Sea | sea | | |
| `nwg` | Norwegian Sea | sea | | |
| `nwy` | Norway | coastal | SC | |
| `par` | Paris | inland | SC | france |
| `pic` | Picardy | coastal | | |
| `pie` | Piedmont | coastal | | |
| `por` | Portugal | coastal | SC | |
| `pru` | Prussia | coastal | | |
| `rom` | Rome | coastal | SC | italy |
| `ruh` | Ruhr | inland | | |
| `rum` | Rumania | coastal | SC | |
| `ser` | Serbia | inland | SC | |
| `sev` | Sevastopol | coastal | SC | russia |
| `sil` | Silesia | inland | | |
| `ska` | Skagerrak | sea | | |
| `smy` | Smyrna | coastal | SC | turkey |
| `spa` | Spain | coastal | SC | |
| `stp` | St Petersburg | coastal | SC | russia |
| `swe` | Sweden | coastal | SC | |
| `syr` | Syria | coastal | | |
| `tri` | Trieste | coastal | SC | austria |
| `tun` | Tunis | coastal | SC | |
| `tus` | Tuscany | coastal | | |
| `tyr` | Tyrolia | inland | | |
| `tys` | Tyrrhenian Sea | sea | | |
| `ukr` | Ukraine | inland | | |
| `ven` | Venice | coastal | SC | italy |
| `vie` | Vienna | inland | SC | austria |
| `wal` | Wales | coastal | | |
| `war` | Warsaw | inland | SC | russia |
| `wes` | Western Mediterranean | sea | | |
| `yor` | Yorkshire | coastal | | |

In total: 75 provinces (14 inland, 42 coastal, 19 sea), 34 supply centers, and 22 home centers across the seven powers.

## Map

*Arrives in 0.1.0.*

The gem has one map, the classic map, built into the gem. A caller gets it with one call and passes no file path. The map and its records (powers and provinces) are query-only: they are not value objects, and have no documented hash form and no `from_h`. A position refers to its map only by identifier, `"classic"` (decided in Issue #56). Every list the map returns is sorted by identifier.

```ruby
map = TA::Map.classic
map.id                                   # => "classic"
map.powers.map(&:id)                     # => [:austria, :england, :france, :germany, :italy, :russia, :turkey]
map.provinces.size                       # => 75
map.province(:spa).coasts                # => [:nc, :sc]
map.coasts(:par)                         # => []
map.adjacent?(:fleet, L.new(province: :mao), L.new(province: :spa, coast: :nc))   # => true
map.adjacent?(:fleet, L.new(province: :gol), L.new(province: :spa, coast: :nc))   # => false
map.adjacent?(:army,  L.new(province: :par), L.new(province: :bur))               # => true
map.supply_centers.size                  # => 34
map.home_centers(:england)               # => [:edi, :lon, :lvp]
start = map.starting_position
[start.season, start.year, start.phase]  # => [:spring, 1901, :movement]
start.units.size                         # => 22
start.ownership.size                     # => 22 (the 12 other centers are unowned, so absent)
```

### `TA::Map.classic`

Returns the classic map, a `TA::Map`.

### `Map#id`

Returns the map's identifier, the `String` `"classic"`.

### `Map#powers` and `Map#power(id)`

`powers` returns the seven powers as an `Array` of `TA::Map::Power`. Each power has:
- `id`: its identifier, such as `:england`;
- `name`: its display name, such as `"England"`.

`power(id)` returns one power. An unknown identifier raises `TA::InvalidInput`.

```ruby
map.power(:england).name                 # => "England"
```

### `Map#provinces` and `Map#province(id)`

`provinces` returns the 75 provinces as an `Array` of `TA::Map::Province`. Each province has:
- `id`: its identifier, such as `:spa`;
- `name`: its full name, such as `"Spain"`;
- `type`: `:inland`, `:coastal` or `:sea`;
- `coasts`: its coasts, or `[]` unless its coast is split;
- `supply_center`: `true` or `false`;
- `home`: the identifier of the power whose home center it is, or `nil`.

`province(id)` returns one province. An unknown identifier raises `TA::InvalidInput`.

```ruby
spa = map.province(:spa)
[spa.name, spa.type, spa.supply_center, spa.home]   # => ["Spain", :coastal, true, nil]
map.province(:lon).home                              # => :england
```

### `Map#coasts(province_id)`

Returns the coasts of a province as an `Array` of `Symbol`: two coasts for `bul`, `spa` and `stp`, and `[]` for every other province. An unknown identifier raises `TA::InvalidInput`.

```ruby
map.coasts(:stp)                         # => [:nc, :sc]
map.coasts(:par)                         # => []
```

### `Map#adjacent?(unit_type, from, to)`

Returns `true` when a unit of the given type (`:army` or `:fleet`) can move from one location to the other in a single step, and `false` otherwise. `from` and `to` are `TA::Location`s.

- For an army, coasts play no part, and a location must not name one.
- For a fleet, the answer depends on the exact coast. A location on a split-coast province must name its coast.

A location that breaks either rule, or names an unknown province or coast, raises `TA::InvalidInput`. So does a unit type other than `:army` or `:fleet` (the strings `"army"` and `"fleet"` included) and a `from` or `to` that isn't a `TA::Location`. The arguments are checked before any answer is worked out, so a call whose other location is also unreachable still raises and doesn't return `false`, and the message shows the offending argument as `inspect` does. Every other pair gets `true` or `false`: an army asked about a location in a sea province, or a fleet about one in an inland province, gets `false`, and the two coasts of one split-coast province are never adjacent to each other.

```ruby
map.adjacent?(:fleet, L.new(province: :mao), L.new(province: :spa, coast: :nc))   # => true
map.adjacent?(:fleet, L.new(province: :gol), L.new(province: :spa, coast: :nc))   # => false
map.adjacent?(:army,  L.new(province: :par), L.new(province: :bur))               # => true
map.adjacent?(:army,  L.new(province: :par), L.new(province: :spa, coast: :nc))   # raises TA::InvalidInput
```

### `Map#supply_centers`

Returns the identifiers of the 34 supply-center provinces, as an `Array` of `Symbol`.

```ruby
map.supply_centers.size                  # => 34
map.supply_centers.first(3)              # => [:ank, :bel, :ber]
```

### `Map#victory_centers`

*Arrives in 0.3.0.* Returns an `Integer`: the number of supply centers that win the game alone, which is more than half of them. 18 for the classic map, which has 34. It comes from the map data, so a map with another number of centers can say its own. See [The next phase](#the-next-phase).

```ruby
map.victory_centers                      # => 18
```

### `Map#home_centers(power_id)`

Returns the identifiers of one power's home centers, as an `Array` of `Symbol`. Across the seven powers there are 22. An unknown power raises `TA::InvalidInput`.

```ruby
map.home_centers(:england)               # => [:edi, :lon, :lvp]
map.home_centers(:russia)                # => [:mos, :sev, :stp, :war]
```

### `Map#starting_position`

Returns the position the game starts from, a `TA::Position` for spring 1901 in the movement phase. In it:
- each power has its starting units;
- each power owns its own home centers;
- the twelve other supply centers are unowned. An unowned center is absent from `ownership`.

```ruby
start = map.starting_position
[start.season, start.year, start.phase]  # => [:spring, 1901, :movement]
start.units.size                         # => 22
start.ownership.size                     # => 22 (the 12 other centers are unowned, so absent)
start.ownership[:lon]                    # => :england
start.ownership.key?(:bel)               # => false
```

## Value objects

*Arrives in 0.1.0, except `TA::Outcome` and `TA::Adjudication`, which arrive in 0.2.0, and the retreat, disband and build orders, `TA::AdjustmentCount` and `TA::NextPhase`, which arrive in 0.3.0.*

Locations, units, dislodged units, positions, orders and check results are value objects, and so are the outcome and adjudication results that arrive in 0.2.0 and `TA::NextPhase`, the next-phase result, that arrives in 0.3.0. (The adjustment count that arrives in 0.3.0, `TA::AdjustmentCount`, is a query result: an immutable `Data` object with no hash form and no `format`, so only the rules about immutability and `new` apply to it. See [Adjustments](#adjustments).) These rules hold for every one of them:

- **Immutable.** Each is a Ruby `Data` class. Its fields can't be changed after it is built.
- **`new` takes symbols.** Identifiers are passed as symbols, as set out in [Identifiers](#identifiers).
- **`to_h` gives the hash form.** Its keys are strings all the way down, and its values are only strings, integers, booleans, `nil`, arrays and hashes, so it can be written as JSON with no custom handling.
- **`from_h` takes exactly that shape.** That is the shape `JSON.parse` returns. A missing key or an unknown key raises `TA::InvalidInput`. So does a `"type"` that doesn't match the order class whose `from_h` was called.
- **Round trip.** Converting an object with `to_h`, writing it as JSON, parsing that JSON and rebuilding it with `from_h` always gives an object equal to the original.
- **`format`.** Storable objects (positions, orders and check results, from 0.2.0 adjudication results, and from 0.3.0 next-phase results) carry a `"format"` key in their hash form. Its value is the integer `1`. There is one value for the whole gem, and it goes up whenever any hash form changes. A storable object's hash form is the same wherever it appears, so an order nested inside another object (from 0.2.0, inside an outcome) still carries `"format"`. A missing or unknown `format` raises `TA::InvalidInput`. A new member of an existing set (an order type, a result symbol, a rejection reason) is an addition, not a change of any hash form, so it doesn't raise `format`; a value that uses the new member can't be read by an older release of the gem. Other value objects only ever appear nested, and carry no `format`. The one exception is `TA::AdjustmentCount` (from 0.3.0): it is a query result that is never stored or nested, so it has no hash form and no `format`.
- **Canonical order.** List fields are put into a fixed order when the object is built, and then frozen (see [Canonical order](#canonical-order)).
- **Validated on construction.** Every value object is checked against the classic map, whether it is built with `new` or with `from_h`. An object that can't exist on that map raises `TA::InvalidInput` (see [Impossible objects](#impossible-objects)). This will be revisited if other maps arrive.
- **Strict everywhere.** `new`, `from_h` and `with` all validate, so none can make an object that `new` would refuse. A field of the wrong type raises `TA::InvalidInput`, never Ruby's `TypeError` or `NoMethodError`. `from_h` checks every identifier against the map's known identifiers before it makes a `Symbol` of it, so text a caller sends never becomes a symbol unchecked, and its message shows the caller's own string.
- **Your arguments stay yours.** A value object copies the lists, the ownership hash and the map string it is given, so the caller's own are never frozen or changed and the object holds no reference to them. `from_h` leaves its argument unchanged and accepts a frozen one.
- **Well formed is not consistent.** A value object is checked only for being a possible object. Some relations between its parts belong to the rules and are not checked when it is built: a standoff province may hold a unit, an owned center may have no unit on it, and a dislodged unit's attacker may not neighbor it. Any `Integer` is a valid `year`.
- **`Marshal`.** A `Marshal.dump` and `Marshal.load` round trip keeps all of the above: it returns an equal, deeply frozen object, and a payload in the form `Marshal.dump` writes for these objects, edited to describe an impossible object, raises `TA::InvalidInput` on load, as `from_h` would. `Marshal.load` is still never safe on bytes you don't trust: a payload built by hand in Ruby's plain struct format skips every check, and no Ruby code in the gem can stop that. This matters for anything that caches values with `Marshal`, as Rails' default cache does.

```ruby
O.from_h({"type" => "hold", "power" => "england", "at" => "lon"})                 # raises TA::InvalidInput: missing "format"
O.from_h({"format" => 2, "type" => "hold", "power" => "england", "at" => "lon"})  # raises TA::InvalidInput: unknown format 2
```

A value object is only checked for being well formed. An order that breaks a rule of the game, such as a move to a province the unit can't reach, is still a valid order object. Judging it is the job of checking (see [Checking an order](#checking-an-order)).

### Province fields and location fields

Every field of an order that names a place is one of two kinds:

- A **province field** holds a province identifier and nothing else. It never holds a coast. A coast given in a province field is malformed input, and raises `TA::InvalidInput`.
- A **location field** holds a `TA::Location`: a province, plus a coast when the province has split coasts.

In orders, `at`, `target`, `from` and `to` are province fields (this includes `Build#at`). `Move#destination` and `Retreat#destination` are the only location fields.

Two fields of `TA::Order::Build` (from 0.3.0) are of neither kind. `unit_type` is a unit-type identifier, `:army` or `:fleet`. `coast` is a coast identifier or `nil`, and when set it must be one of the coasts of the order's `at` province (see [Build orders](#build-orders)).

### `TA::Location`

A place on the board. It carries no `format`.

- `province`: a province identifier.
- `coast`: a coast identifier, or `nil`. It defaults to `nil`. When set, it must be one of the province's own coasts.

```ruby
L.new(province: :spa, coast: :nc).to_h   # => {"province" => "spa", "coast" => "nc"}
L.new(province: :bud).to_h               # => {"province" => "bud", "coast" => nil}
```

### `TA::Unit`

An army or a fleet on the board. It carries no `format`.

- `power`: a power identifier.
- `type`: `:army` or `:fleet`.
- `location`: a `TA::Location`. An army's location never names a coast. A fleet's location names a coast exactly when its province has split coasts.

```ruby
TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :stp, coast: :sc)).to_h
# => {"power" => "russia", "type" => "fleet", "location" => {"province" => "stp", "coast" => "sc"}}
```

### `TA::DislodgedUnit`

A unit pushed out of its province, waiting to retreat. It carries no `format`.

- `unit`: a `TA::Unit`, at the location it was dislodged from.
- `attacker_from`: a province identifier, with no coast. It names the province the attacking unit came from.
- `by_convoy`: `true` when the attack came by convoy, otherwise `false`.

```ruby
TA::DislodgedUnit.new(
  unit: TA::Unit.new(power: :austria, type: :army, location: L.new(province: :ser)),
  attacker_from: :bul, by_convoy: false
).to_h
# => {"unit" => {"power" => "austria", "type" => "army", "location" => {"province" => "ser", "coast" => nil}},
#     "attacker_from" => "bul", "by_convoy" => false}
```

### `TA::Position`

The state of the board at one moment. It carries `format`.

- `map`: the map identifier, the `String` `"classic"`.
- `season`: `:spring` or `:fall`.
- `year`: an `Integer`, such as `1901`.
- `phase`: `:movement`, `:retreat` or `:adjustment`.
- `units`: an `Array` of `TA::Unit`, the units on the board. No two share a province.
- `ownership`: a `Hash` from supply-center identifier to power identifier. An unowned center is absent.
- `dislodged_units`: an `Array` of `TA::DislodgedUnit`. These are kept apart from `units`, so a dislodged unit may share a province with the unit that dislodged it. Always empty in a movement phase.
- `standoffs`: an `Array` of province identifiers, the provinces left empty by a standoff. Always empty in a movement phase.

```ruby
position = TA::Position.new(
  map: "classic", season: :spring, year: 1901, phase: :movement,
  units: [TA::Unit.new(power: :austria, type: :army, location: L.new(province: :bud)),
          TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :stp, coast: :sc))],
  ownership: {bud: :austria, stp: :russia},
  dislodged_units: [], standoffs: []
)
position.to_h
# => {"format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "movement",
#     "units" => [{"power" => "austria", "type" => "army", "location" => {"province" => "bud", "coast" => nil}},
#                 {"power" => "russia", "type" => "fleet", "location" => {"province" => "stp", "coast" => "sc"}}],
#     "ownership" => {"bud" => "austria", "stp" => "russia"},
#     "dislodged_units" => [], "standoffs" => []}
TA::Position.from_h(JSON.parse(JSON.generate(position.to_h))) == position   # => true
```

### `TA::Order`

`TA::Order` is a module that holds the nine order classes: the six movement orders below, the two retreat-phase orders `Retreat` and `Disband` (see [Retreats](#retreats)), and the adjustment-phase order `Build` (see [Adjustments](#adjustments)). Every order carries `format`, and its hash form has a `"type"` key naming the order class. Every order has these two fields:

- `power`: the power giving the order.
- `at`: a province field, the province of the ordered unit.

`TA::Order.from_h` reads `"type"` and builds the matching class. The types are `"hold"`, `"move"`, `"move_via_convoy"`, `"support_hold"`, `"support_move"`, `"convoy"`, `"retreat"`, `"disband"` and `"build"`. Any other type raises `TA::InvalidInput`. Each order class also has its own `from_h`, which raises `TA::InvalidInput` when given a hash of another type.

```ruby
O.from_h({"format" => 1, "type" => "hold", "power" => "england", "at" => "lon"})
# => #<data Trucebearer::Adjudicator::Order::Hold power=:england, at=:lon>
O::Move.from_h({"format" => 1, "type" => "hold", "power" => "england", "at" => "lon"})
# raises TA::InvalidInput
```

#### `TA::Order::Hold`

The unit stays where it is. Type `"hold"`. Fields: `power` and `at` only.

```ruby
O::Hold.new(power: :england, at: :lon).to_h
# => {"format" => 1, "type" => "hold", "power" => "england", "at" => "lon"}
```

#### `TA::Order::Move`

The unit moves to another province. An army's move may go by convoy when a convoy chain links the two (see [Checking an order](#checking-an-order)). How such a move is adjudicated arrives in 0.2.0 (see [Adjudicating a movement phase](#adjudicating-a-movement-phase)). Type `"move"`. Fields:

- `power` and `at`, as above.
- `destination`: a location field, a `TA::Location`. A fleet moving to a province with split coasts names the coast.

```ruby
O::Move.new(power: :france, at: :mao, destination: L.new(province: :spa, coast: :nc)).to_h
# => {"format" => 1, "type" => "move", "power" => "france", "at" => "mao", "destination" => {"province" => "spa", "coast" => "nc"}}
```

#### `TA::Order::MoveViaConvoy`

An army moves to a province next to it, but by convoy rather than by land. Type `"move_via_convoy"`. Fields:

- `power` and `at`, as above.
- `to`: a province field, the destination.

```ruby
O::MoveViaConvoy.new(power: :england, at: :lon, to: :wal).to_h
# => {"format" => 1, "type" => "move_via_convoy", "power" => "england", "at" => "lon", "to" => "wal"}
```

#### `TA::Order::SupportHold`

The unit supports a unit that isn't moving. Type `"support_hold"`. Fields:

- `power` and `at`, as above.
- `target`: a province field, the province of the supported unit.

```ruby
O::SupportHold.new(power: :germany, at: :mun, target: :ber).to_h
# => {"format" => 1, "type" => "support_hold", "power" => "germany", "at" => "mun", "target" => "ber"}
```

#### `TA::Order::SupportMove`

The unit supports another unit's move. Type `"support_move"`. Fields:

- `power` and `at`, as above.
- `from`: a province field, the province the supported unit moves from.
- `to`: a province field, the province it moves to. A support never names a coast.

```ruby
O::SupportMove.new(power: :france, at: :por, from: :mao, to: :spa).to_h
# => {"format" => 1, "type" => "support_move", "power" => "france", "at" => "por", "from" => "mao", "to" => "spa"}
```

#### `TA::Order::Convoy`

A fleet at sea carries an army across. Type `"convoy"`. Fields:

- `power` and `at`, as above.
- `from`: a province field, the province the army moves from.
- `to`: a province field, the province it moves to.

```ruby
O::Convoy.new(power: :england, at: :nth, from: :lon, to: :nwy).to_h
# => {"format" => 1, "type" => "convoy", "power" => "england", "at" => "nth", "from" => "lon", "to" => "nwy"}
```

#### `TA::Order::Retreat`

*Arrives in 0.3.0.* A dislodged unit moves to another place in the retreat phase. Type `"retreat"`. Fields: `power` and `at` (the province the unit was dislodged from), and `destination`, a location field, so a fleet names the coast it goes to. What makes a retreat legal is under [Retreats](#retreats).

#### `TA::Order::Disband`

*Arrives in 0.3.0.* A unit is removed: a dislodged unit in the retreat phase, and, in an adjustment phase, a unit of the board that its power gives up (see [Adjustments](#adjustments)). Type `"disband"`. Fields: `power` and `at` only. See [Retreats](#retreats).

#### `TA::Order::Build`

*Arrives in 0.3.0.* A new unit is placed in a home center in the adjustment phase. Type `"build"`. Fields: `power`, `at` (a province field, the province where the unit is built), `unit_type` (`:army` or `:fleet`) and `coast` (a coast of `at`, or `nil`; it defaults to `nil`). See [Build orders](#build-orders).

```ruby
O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc).to_h
# => {"format" => 1, "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "sc"}
```

### `TA::CheckResult`

The answer to checking one order. It carries `format`.

- `legal`: `true` or `false`.
- `reasons`: an `Array` of rejection-reason symbols. It is empty when `legal` is `true`, and holds exactly one reason when `legal` is `false`. The reasons are listed under [Checking an order](#checking-an-order).

```ruby
TA::CheckResult.new(legal: false, reasons: [:foreign_unit]).to_h
# => {"format" => 1, "legal" => false, "reasons" => ["foreign_unit"]}
TA::CheckResult.new(legal: true, reasons: []).to_h
# => {"format" => 1, "legal" => true, "reasons" => []}
```

### `TA::Outcome`

*Arrives in 0.2.0.*

What happened to one order in an adjudicated phase. It carries no `format` of its own, since it only ever appears inside an adjudication result, but its `order` keeps the order's own `format`. Only the fields are described here. What each value means comes later (see [Adjudicating a movement phase](#adjudicating-a-movement-phase)).

- `order`: one of the nine order classes above.
- `result`: one of `:void`, `:held`, `:no_route`, `:bounced`, `:succeeded`, `:unmatched`, `:cut`, `:given`, `:disrupted`, `:disbanded` or `:ignored`.
- `submitted`: `true` for an order that was handed in, `false` for an implied hold (or an implied disband: in a retreat phase the removal of a dislodged unit with no legal order, in an adjustment phase the removal by civil disorder).
- `dislodged`: `true` when the unit following this order was dislodged, otherwise `false`.

```ruby
TA::Outcome.new(order: O::Hold.new(power: :england, at: :lon), result: :held, submitted: false, dislodged: false).to_h
# => {"order" => {"format" => 1, "type" => "hold", "power" => "england", "at" => "lon"},
#     "result" => "held", "submitted" => false, "dislodged" => false}
```

### `TA::Adjudication`

*Arrives in 0.2.0.*

The result of adjudicating a phase. It carries `format`. Only the fields are described here. What they mean comes later (see [Adjudicating a movement phase](#adjudicating-a-movement-phase)).

- `outcomes`: an `Array` of `TA::Outcome`. It keeps the order the adjudication gives it, and is not sorted.
- `paradox`: `true` or `false`.
- `position`: a `TA::Position`, the position after the phase.

The example below adjudicates a position, `pos`, that holds only England's fleet in London, with London owned by England. The fleet is ordered to hold.

```ruby
pos = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
  units: [TA::Unit.new(power: :england, type: :fleet, location: L.new(province: :lon))],
  ownership: {lon: :england}, dislodged_units: [], standoffs: [])
adjudication = TA.adjudicate(pos, [O::Hold.new(power: :england, at: :lon)])
adjudication.to_h
# => {"format" => 1,
#     "outcomes" => [{"order" => {"format" => 1, "type" => "hold", "power" => "england", "at" => "lon"},
#                     "result" => "held", "submitted" => true, "dislodged" => false}],
#     "paradox" => false,
#     "position" => {"format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "retreat",
#                    "units" => [{"power" => "england", "type" => "fleet", "location" => {"province" => "lon", "coast" => nil}}],
#                    "ownership" => {"lon" => "england"}, "dislodged_units" => [], "standoffs" => []}}
```

### Canonical order

When a value object is built, its list fields are sorted into a fixed order and frozen. Two objects with the same contents are therefore equal, and give the same hash form, whatever order the lists were given in.

- A position's `units` and `dislodged_units` are sorted by the unit's province.
- A position's `standoffs` are sorted by identifier.
- `to_h` writes a position's `ownership` keys sorted by province.
- From 0.2.0, an adjudication's `outcomes` are the exception. They keep the order the adjudication gives them.

```ruby
army  = TA::Unit.new(power: :austria, type: :army, location: L.new(province: :bud))
fleet = TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :stp, coast: :sc))
spring = {map: "classic", season: :spring, year: 1901, phase: :movement, dislodged_units: [], standoffs: []}
a = TA::Position.new(**spring, units: [army, fleet], ownership: {bud: :austria, stp: :russia})
b = TA::Position.new(**spring, units: [fleet, army], ownership: {stp: :russia, bud: :austria})
a == b                                   # => true
a.to_h == b.to_h                         # => true
b.units.map { _1.location.province }     # => [:bud, :stp]
b.to_h["ownership"].keys                 # => ["bud", "stp"]
```

### Impossible objects

Each object below can't exist on the classic map (or, from 0.2.0, can't be the result of an adjudication), so building it raises `TA::InvalidInput`. This holds whether it is built with `new` or with `from_h`. The examples reuse `army`, `fleet` and `spring` from [Canonical order](#canonical-order).

```ruby
# Two units on the board in one province. (A dislodged unit doesn't count.)
TA::Position.new(**spring, ownership: {},
  units: [TA::Unit.new(power: :france, type: :army, location: L.new(province: :bur)),
          TA::Unit.new(power: :germany, type: :army, location: L.new(province: :bur))])

# A fleet in an inland province, or an army in a sea province.
TA::Unit.new(power: :germany, type: :fleet, location: L.new(province: :mun))
TA::Unit.new(power: :england, type: :army, location: L.new(province: :nth))

# An army with a coast.
TA::Unit.new(power: :france, type: :army, location: L.new(province: :spa, coast: :nc))

# A fleet on a province with split coasts, with no coast given.
TA::Unit.new(power: :france, type: :fleet, location: L.new(province: :spa))

# A coast the province doesn't have.
L.new(province: :par, coast: :nc)
L.new(province: :bul, coast: :nc)

# An unknown identifier, or a map other than "classic".
L.new(province: :xyz)
TA::Position.from_h(JSON.parse(JSON.generate(a.to_h)).merge("map" => "modern"))

# Ownership of a province that isn't a supply center.
TA::Position.new(**spring, units: [army], ownership: {bur: :france})

# A movement-phase position with dislodged units or standoffs.
TA::Position.new(**spring.merge(standoffs: [:bur]), units: [army], ownership: {})
TA::Position.new(**spring.merge(dislodged_units: [TA::DislodgedUnit.new(unit: fleet, attacker_from: :fin, by_convoy: false)]),
  units: [army], ownership: {})

# The same province twice in the standoffs.
TA::Position.new(**spring.merge(phase: :retreat, standoffs: [:bur, :bur]), units: [army], ownership: {})

# Two dislodged units in one province.
TA::Position.new(**spring.merge(phase: :retreat, dislodged_units: [fleet, fleet].map { TA::DislodgedUnit.new(unit: _1, attacker_from: :fin, by_convoy: false) }), units: [army], ownership: {})

# A check result whose legal flag and reasons disagree.
TA::CheckResult.new(legal: true, reasons: [:own_province])
TA::CheckResult.new(legal: false, reasons: [])
TA::CheckResult.new(legal: false, reasons: [:own_province, :not_reachable])

# From 0.2.0: an outcome with a result its order class can't have, a void order that is dislodged,
# a move that succeeded and was dislodged, or an implied hold that isn't a held Hold. From 0.3.0,
# also a retreat, disband or build that is dislodged (the last one from 0.3.0 with the adjustment
# phase), and an implied outcome that is neither a held Hold nor a disbanded Disband. A Build outcome
# is `:void`, `:succeeded` or `:ignored` only, so `:held` for a Build is impossible too.
hold = O::Hold.new(power: :england, at: :lon)
TA::Outcome.new(order: hold, result: :bounced, submitted: true, dislodged: false)
TA::Outcome.new(order: hold, result: :void, submitted: true, dislodged: true)
TA::Outcome.new(order: hold, result: :void, submitted: false, dislodged: false)
TA::Outcome.new(order: O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth)),
                result: :succeeded, submitted: true, dislodged: true)   # a unit that moved isn't dislodged
TA::Outcome.new(order: O::Disband.new(power: :england, at: :lon), result: :disbanded, submitted: true, dislodged: true)
TA::Outcome.new(order: O::Disband.new(power: :england, at: :lon), result: :void, submitted: false, dislodged: false)

# From 0.2.0: an adjudication with a submitted outcome after an implied hold (from 0.3.0, or an implied disband), with implied holds
# that aren't in ascending order of province, or with two submitted outcomes for one power and
# province, unless its position is in the adjustment phase. (From 0.3.0, `TA.adjudicate` raises for such
# orders in a movement or retreat phase only: in an adjustment phase the later one is `:ignored`.)
held = ->(power, at, submitted) { TA::Outcome.new(order: O::Hold.new(power: power, at: at), result: :held, submitted: submitted, dislodged: false) }
TA::Adjudication.new(outcomes: [held.(:france, :bre, false), held.(:england, :lon, true)], paradox: false, position: a)
TA::Adjudication.new(outcomes: [held.(:france, :bre, false), held.(:england, :bel, false)], paradox: false, position: a)
TA::Adjudication.new(outcomes: [held.(:england, :lon, true), held.(:england, :lon, true)], paradox: false, position: a)

# From 0.3.0, an adjudication whose position is not in the adjustment phase with a result of `:ignored`,
# or with a Build outcome other than `:void`; and one whose position is in the adjustment phase with an
# implied hold (an adjustment phase has implied disbands only).
build = O::Build.new(power: :germany, at: :kie, unit_type: :army)
TA::Adjudication.new(outcomes: [TA::Outcome.new(order: build, result: :succeeded, submitted: true, dislodged: false)], paradox: false, position: a)
TA::Adjudication.new(outcomes: [held.(:england, :lon, false)], paradox: false,
  position: TA::Position.from_h(a.to_h.merge("phase" => "adjustment")))
```

An `Adjudication` may hold two submitted outcomes for one power and province only when its position is in the adjustment phase, where `TA.adjudicate` makes the later of two such orders `:ignored` (see [Adjustments](#adjustments)). The result `:ignored`, and a `Build` outcome that is not `:void`, likewise belong to an adjustment result. An adjustment result has no implied hold.

## Checking an order

*Arrives in 0.1.0. From 0.3.0 it also checks the retreat, disband and build orders, with eight more rejection reasons and a wider `:wrong_phase`.*

`TA.check(position, order)` takes a `TA::Position` and one order, and returns a `TA::CheckResult` saying whether that order is legal in that position.

- **The position alone decides.** Checking looks only at the position and the order. It never looks at any other order, submitted or not. A unit being supported or convoyed may belong to any power, including another power than the one giving the order.
- **At most one reason.** A legal order has no reasons. An order that is not legal has exactly one: the first condition that fails, in the precedence given for its order type below. `reasons` stays a list so that a later version may report more than one.
- **Never an exception for a broken rule.** An order that breaks the rules gives a result with `legal: false`. Only malformed input raises `TA::InvalidInput`, and a value object that was built without raising is never malformed.

```ruby
start = TA::Map.classic.starting_position
TA.check(start, O::Hold.new(power: :england, at: :lon))
# => #<data Trucebearer::Adjudicator::CheckResult legal=true, reasons=[]>
TA.check(start, O::Hold.new(power: :france, at: :lon))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:foreign_unit]>
TA.check(start, O::Move.new(power: :england, at: :lon, destination: L.new(province: :bel)))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:not_reachable]>   # London holds a fleet, which can't reach Belgium
TA.check(start, O::Move.new(power: :russia, at: :sev, destination: L.new(province: :rum)))
# => #<data Trucebearer::Adjudicator::CheckResult legal=true, reasons=[]>
TA.check(start, O::Move.new(power: :france, at: :mar, destination: L.new(province: :spa, coast: :nc)))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:coast_not_allowed]>   # Marseilles holds an army
TA.check(start, O::MoveViaConvoy.new(power: :england, at: :lvp, to: :wal))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:no_convoy_route]>   # no fleet is at sea yet
TA.check(start, O::SupportMove.new(power: :austria, at: :vie, from: :war, to: :gal))
# => #<data Trucebearer::Adjudicator::CheckResult legal=true, reasons=[]>   # Austria may support a Russian army
at_sea = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, ownership: {},
  dislodged_units: [], standoffs: [],
  units: [TA::Unit.new(power: :france, type: :fleet, location: L.new(province: :mao)),
          TA::Unit.new(power: :france, type: :fleet, location: L.new(province: :gol))])
TA.check(at_sea, O::Move.new(power: :france, at: :mao, destination: L.new(province: :spa)))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:coast_required]>   # both coasts reachable; one must be named
TA.check(at_sea, O::Move.new(power: :france, at: :gol, destination: L.new(province: :spa, coast: :nc)))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:coast_unreachable]>   # the Gulf of Lyon touches only the south coast
retreat = TA::Position.from_h(start.to_h.merge("phase" => "retreat"))
TA.check(retreat, O::Hold.new(power: :england, at: :lon))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:wrong_phase]>
TA.check(start, O::Hold.new(power: :england, at: :wal))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:no_such_unit]>
TA.check(start, O::SupportHold.new(power: :germany, at: :mun, target: :ber))
# => #<data Trucebearer::Adjudicator::CheckResult legal=true, reasons=[]>
TA.check(start, O::SupportHold.new(power: :germany, at: :mun, target: :sil))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:no_unit]>
TA.check(start, O::Convoy.new(power: :england, at: :lon, from: :lvp, to: :bel))
# => #<data Trucebearer::Adjudicator::CheckResult legal=false, reasons=[:not_fleet_at_sea]>   # London is coastal, not a sea province
```

### Terms used in checking

- **Can reach.** A unit can reach a province when the map's adjacency for its unit type joins the unit's current location to that province. For a fleet, the step must start from the coast the fleet is on, and it is enough to reach any one coast of the province (DATC 6.A.9, 6.A.10, 6.B.4, 6.B.5).
- **Convoy chain.** A sequence of different sea provinces, each with a fleet of any power in it, that links two different coastal provinces: the first sea province borders the origin, each one borders the next, and the last borders the destination. Coasts at the two ends don't matter (DATC 6.B.18, 6.B.19).
- **Minimal convoy chain.** A convoy chain that stops being a chain between the same two provinces if any one or more of its fleets are taken out (DATC 4.E.1, 6.G.19).

### When each order type is legal

Every one of the six movement orders first needs a movement-phase position, a unit in its `at` province, and that unit to belong to the order's `power`. (`Retreat` and `Disband` are judged under [Retreats](#retreats) and, for a `Disband` in an adjustment phase and for `Build`, under [Adjustments](#adjustments).) Beyond that:

- **Hold** needs nothing more.
- **Move** is legal when the destination is a province other than the unit's own (DATC 6.A.4, 6.A.5) and either the unit can reach it, or the unit is an army and the position has a convoy chain from its province to the destination. A fleet never moves by convoy chain (DATC 6.A.1, 6.A.7). The destination's coast must also fit: an army names none, and a fleet moving to a province with split coasts names one it can reach.
- **MoveViaConvoy** is legal when the unit is an army, the destination is another province, the army could also get there by land, and the position has a convoy chain from its province to the destination. The tag only exists to pick the sea route to a neighboring province. Refusing it for a province the army can't reach by land is our own input-contract choice; DATC 4.A.3 doesn't demand it.
- **SupportHold** is legal when the supported province isn't the supporter's own (DATC 6.A.8), some unit stands there, and the supporter can reach it.
- **SupportMove** is legal when:
  - neither the origin nor the destination is the supporter's own province (DATC 6.D.34);
  - the origin and destination differ;
  - a unit stands in the origin;
  - the supporter can reach the destination;
  - the unit in the origin could make that move as a plain move, to some coast of the destination, without a convoy chain that runs through the supporter's province (DATC 6.D.31).
- **Convoy** is legal when the ordered unit is a fleet in a sea province, the origin and destination are two different coastal provinces, an army stands in the origin, and the fleet is part of at least one minimal convoy chain from the origin to the destination (DATC 6.G.19).

### Rejection reasons

Each order type checks its conditions in the order below, and the first that fails gives the reason. A condition shared by several order types gives the same symbol in each.

| Order type | Reasons, in precedence order |
|---|---|
| every order, checked first | `:wrong_phase`, `:no_such_unit`, `:foreign_unit` |
| Hold | none further |
| Move | `:own_province`, `:not_reachable`, `:coast_not_allowed`, `:coast_required`, `:coast_unreachable` |
| MoveViaConvoy | `:not_army`, `:own_province`, `:not_adjacent`, `:no_convoy_route` |
| SupportHold | `:own_province`, `:no_unit`, `:not_reachable` |
| SupportMove | `:own_province`, `:same_province`, `:no_unit`, `:not_reachable`, `:move_impossible` |
| Convoy | `:not_fleet_at_sea`, `:bad_endpoints`, `:no_unit`, `:not_on_chain` |
| Retreat | `:own_province`, `:not_reachable`, `:coast_not_allowed`, `:coast_required`, `:coast_unreachable`, `:attacker_province`, `:occupied`, `:standoff` |
| Disband (retreat) | none further |
| Build | `:wrong_phase`, `:no_builds_due`, `:not_home_center`, `:center_not_owned`, `:occupied`, `:fleet_not_allowed`, `:coast_not_allowed`, `:coast_required` |
| Disband (adjustment) | `:no_such_unit`, `:foreign_unit`, `:no_disbands_due` |

What each reason means:

- `:wrong_phase`: the order's class doesn't belong to the position's phase: a movement order belongs to a movement phase, a `Retreat` to a retreat phase, a `Build` to an adjustment phase, and a `Disband` to a retreat phase and to an adjustment phase. No other reason is ever given alongside it.
- `:no_such_unit`: there is no unit in the order's `at` province, so the ordered unit isn't on the board. For a retreat order, or a disband in a retreat phase, there is no dislodged unit there. For a disband in an adjustment phase, no unit of `units` stands there.
- `:foreign_unit`: the ordered unit belongs to a power other than the one giving the order (DATC 6.A.6).
- `:own_province`: the order points at the unit's own province. For a move or a retreat, that is the destination. For a support to hold, it is the supported province. For a support to move, it is either the origin or the destination (DATC 6.A.4, 6.A.5, 6.A.8, 6.D.34).
- `:not_reachable`: the unit can't reach the province it needs to. For a move, that is the destination, with no convoy chain to help an army. For a retreat, the destination is one no single step reaches: a convoy never carries a retreat (DATC 6.H.3, 6.H.13). For a support, it is the supported province or the destination (DATC 6.A.1, 6.A.7, 6.A.10).
- `:coast_not_allowed`: an army's move or retreat names a coast, or an army is built with a coast. This is the strict option of DATC 4.B.6, and departs from the preferred result of 6.B.12 (see `ruleset.md`).
- `:coast_required`: a fleet's move or retreat to a province with split coasts names no coast, even when only one coast is in reach, or a fleet is built in such a province with no coast named. This is the strict option of DATC 4.B.2, and departs from the preferred result of 6.B.2 (see `ruleset.md`); for a build it is the case of 6.B.14.
- `:coast_unreachable`: a fleet's move or retreat names a coast it can't reach. The coast is never corrected for the caller (DATC 4.B.3, 6.B.3).
- `:not_army`: a move via convoy is ordered for a fleet.
- `:not_adjacent`: a move via convoy names a province the army couldn't reach by land (DATC 4.A.3).
- `:no_convoy_route`: a move via convoy has no convoy chain in the position.
- `:same_province`: a support to move names the same province as origin and destination.
- `:no_unit`: the province the order refers to has no suitable unit: no unit at all in the supported province or the support's origin, or no army in the convoy's origin.
- `:move_impossible`: the unit in the support's origin couldn't make the supported move itself, judged without any convoy chain through the supporter's province (DATC 6.D.31).
- `:not_fleet_at_sea`: a convoy is ordered for an army, or for a fleet that isn't in a sea province.
- `:bad_endpoints`: a convoy's origin and destination are the same province, or either of them isn't coastal.
- `:not_on_chain`: the convoying fleet isn't part of any minimal convoy chain from the origin to the destination (DATC 6.G.19).
- `:attacker_province`: a retreat goes to the province the attack came from, and the attack didn't come by convoy. The whole province is closed, both coasts included (DATC 6.H.5, 6.H.10, 6.H.15).
- `:occupied`: a retreat goes to a province where a unit of `units` stands, or a build is ordered in one (on any coast, whoever owns the unit; DATC 6.I.3, 6.I.4).
- `:standoff`: a retreat goes to a province left empty by a standoff, both coasts included (DATC 6.H.6, 6.H.17).
- `:no_builds_due`: a build is ordered by a power whose count has no builds (its owned centers don't outnumber its units).
- `:not_home_center`: a build is ordered in a province that isn't a home center of the ordering power (DATC 6.I.6).
- `:center_not_owned`: a build is ordered in one of the power's home centers that the power doesn't own now (DATC 6.I.5).
- `:fleet_not_allowed`: a fleet is built in a province with no coast, that is, an inland province (DATC 6.I.2).
- `:no_disbands_due`: a disband is ordered in an adjustment position by a power whose count has no disbands (its units don't outnumber its owned centers).

## Legal orders

*Arrives in 0.1.0. From 0.3.0 it also lists the orders of a retreat or an adjustment position.*

`TA.legal_orders(position, unit)` takes a `TA::Position` and a `TA::Unit`, and returns an `Array` of every legal order for that unit.

- **The same answer as checking.** Every order in the list passes [`TA.check`](#checking-an-order), and every order for the unit that passes `TA.check` is in the list. Each order has one accepted form, so the list is always finite.
- **The position alone decides.** Like checking, the list depends only on the position, never on what anyone has ordered.
- **The owner gives every order.** Each listed order names the unit's owner as its `power`.
- **Supports for moves nobody has ordered** are included, since checking doesn't look at other orders.
- **One move per coast.** A fleet that can reach a province with split coasts gets one move for each coast it can reach, and no move without a coast.
- **Moves by convoy.** For an army with a convoy chain to a province, a province it can't reach by land appears as a plain move only. A province it can reach by land appears both as a plain move and as a move via convoy.
- **Empty, never an exception.** The list is empty when the unit isn't on the board (in a retreat position, isn't one of its dislodged units). In an adjustment position it is empty too, for every unit whose power has no disbands due (see [Adjustments](#adjustments)). For a retreat position, see [Retreats](#retreats). A unit is on the board only when the position holds a unit with the same power, type and location. Only an argument that isn't a `TA::Position` or a `TA::Unit` raises `TA::InvalidInput`.

### List order

The list comes in this order, and the same call always gives the same list. Provinces and coasts sort by identifier.

1. the hold
2. moves, by destination province and then coast
3. moves via convoy, by destination
4. supports to hold, by target
5. supports to move, by origin and then destination
6. convoys, by origin and then destination

```ruby
start = TA::Map.classic.starting_position
fleet = TA::Unit.new(power: :england, type: :fleet, location: L.new(province: :lon))
TA.legal_orders(start, fleet).first(3)
# => [O::Hold.new(power: :england, at: :lon),
#     O::Move.new(power: :england, at: :lon, destination: L.new(province: :eng)),
#     O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth))]
TA.legal_orders(start, TA::Unit.new(power: :france, type: :fleet, location: L.new(province: :lon)))
# => []   # no French fleet is in London
```

The next examples reuse `at_sea` and `retreat` from [Checking an order](#checking-an-order). They also use `ln`, a movement position that holds only England's army in London and fleet in the North Sea. By land, the army in London can reach only `wal` and `yor`. The fleet in `nth` links London by sea to the coastal provinces `bel`, `den`, `edi`, `hol`, `nwy` and `yor`. So `yor` is the only destination the army can reach both by land and by convoy.

```ruby
vie = TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie))
TA.legal_orders(start, vie).include?(O::SupportMove.new(power: :austria, at: :vie, from: :war, to: :gal))
# => true   (a support for a move nobody has ordered)
mao = TA::Unit.new(power: :france, type: :fleet, location: L.new(province: :mao))
TA.legal_orders(at_sea, mao).select { O::Move === _1 && _1.destination.province == :spa }.map { _1.destination.coast }
# => [:nc, :sc]   (one move per reachable coast, none without a coast)
ln = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, ownership: {},
  dislodged_units: [], standoffs: [],
  units: [TA::Unit.new(power: :england, type: :army, location: L.new(province: :lon)),
          TA::Unit.new(power: :england, type: :fleet, location: L.new(province: :nth))])
army = TA::Unit.new(power: :england, type: :army, location: L.new(province: :lon))
TA.legal_orders(ln, army).grep(O::MoveViaConvoy).map(&:to)                            # => [:yor]
TA.legal_orders(ln, army).any? { O::Move === _1 && _1.destination.province == :nwy }  # => true  (plain move, by convoy)
TA.legal_orders(retreat, fleet)                                                        # => []
```

## Adjudicating a movement phase

*Arrives in 0.2.0.*

`TA.adjudicate(position, orders)` takes a `TA::Position` in the movement phase (for the retreat phase, see [Retreats](#retreats); for the adjustment phase, see [Adjustments](#adjustments)) and an `Array` of orders, and returns a `TA::Adjudication`: an outcome for every order, whether a convoy paradox was found, and the position after the moves.

For a position in the movement or retreat phase it raises `TA::InvalidInput` in two cases only:

- an argument is of the wrong class: `position` isn't a `TA::Position`, `orders` isn't an `Array`, or an element of `orders` isn't one of the nine order classes;
- one power gives two orders that name the same province in `at`, whether or not a unit stands there, and whether the two orders are identical or not. The app keeps one order per unit, so this is an input-contract choice, not one of the options in DATC 4.D.3. Only the movement and retreat phases keep this rule: an adjustment phase never raises for it (see [Adjustments](#adjustments)).

Orders from different powers for the same unit never raise. Any order from a power that doesn't own the unit is void, and the owner's order stands.

```ruby
start = TA::Map.classic.starting_position
orders = [O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth)),
          O::Move.new(power: :germany, at: :kie, destination: L.new(province: :hol))]
result = TA.adjudicate(start, orders)
result.outcomes.first(2).map(&:result)   # => [:succeeded, :succeeded]
result.outcomes.count { !_1.submitted }  # => 20   (implied holds for the other units)
result.paradox                           # => false
result.position.phase                    # => :retreat
result.position.dislodged_units          # => []
result.outcomes.drop(2).first(3).map { _1.order.at }          # => [:ank, :ber, :bre]  (implied holds, by province)
result.position.units.any? { _1.location.province == :nth }   # => true  (units at their new places)
result.position.ownership == start.ownership                  # => true  (ownership unchanged)

bounce = [O::Move.new(power: :russia, at: :war, destination: L.new(province: :gal)),
          O::Move.new(power: :austria, at: :vie, destination: L.new(province: :gal))]
result = TA.adjudicate(start, bounce)
result.outcomes.first(2).map(&:result)   # => [:bounced, :bounced]
result.position.standoffs                # => [:gal]

TA.adjudicate(start, [O::Hold.new(power: :england, at: :lon), O::Hold.new(power: :england, at: :lon)])
# raises TA::InvalidInput   # two orders from England for the unit in London
```

### The outcome list

`outcomes` holds one `TA::Outcome` for each order passed in, in the order they were given, including orders that turn out to be void. After those comes one implied hold for each unit whose owner gave no legal order for it. An implied hold is a `TA::Order::Hold` given by the unit's owner, with `submitted: false`. The implied holds are sorted by province identifier. (In a retreat phase the implied outcomes are disbands, see [Retreats](#retreats); in an adjustment phase they are the disbands of civil disorder and there is no implied hold, see [Adjustments](#adjustments).)

### Terms used in adjudication

- **Matching.** A support to move, or a convoy, matches a move when both name the same origin province and the same destination province. Coasts don't count, and neither does whether the move is plain or via convoy (DATC 6.G.10, 6.G.14, 6.G.17). A support to hold matches a unit that doesn't move.
- **Moves.** A unit moves when the order it follows is a `Move` or a `MoveViaConvoy`, whether or not the move works (DATC 6.D.8). The order a unit follows is its owner's legal order for it, or else its implied hold.
- **Working convoy route.** For a move that goes by convoy, a convoy chain (see [Terms used in checking](#terms-used-in-checking)) in which each fleet gives a legal convoy order that matches the move, and no fleet is dislodged. A single working route is enough, so the move loses its route only when every chain is broken (DATC 4.A.1). A fleet that the paradox rule set aside (see [Convoy paradoxes](#convoy-paradoxes)) carries nothing, whether or not it is dislodged.
- **Convoy paradox.** A set of orders with no consistent result, or with more than one, because whether a convoying fleet is dislodged turns, directly or by way of other orders, on the move of an army that fleet is carrying (DATC 4.A.2). Units moving in a circle, with no such dependency, are not a paradox (DATC 6.C.4, 6.C.6).

### Outcomes

Each outcome's `result` is one symbol. For each order type, the conditions below are tried in order, and the first that applies gives the result. Every order type tries `:void` first.

| Order type | Outcomes, in precedence order |
|---|---|
| every order, checked first | `:void` |
| Hold | `:held` |
| Move, MoveViaConvoy | `:no_route`, `:bounced`, `:succeeded` |
| SupportHold, SupportMove | `:unmatched`, `:cut`, `:given` |
| Convoy | `:unmatched`, `:disrupted`, `:given` |
| Retreat | `:bounced`, `:succeeded` |
| Disband | `:disbanded`, `:ignored` |
| Build | `:succeeded`, `:ignored` |

What each outcome means:

- `:void`: the order didn't pass [checking](#checking-an-order), so it has no effect (see Void orders, below).
- `:held`: the unit stayed in place.
- `:no_route`: the move needed a convoy route and had no working one, either because no fleet convoyed it or because the convoy was disrupted.
- `:bounced`: the move didn't happen. This covers a bounce against a stronger or equal unit, a standoff, and a lost head-to-head battle. For a retreat, it means another legal retreat named the same province, so every one of them failed and the units are disbanded (see [Retreats](#retreats)).
- `:succeeded`: the unit moved to its destination. For a retreat, the unit retreated there. For a build, the unit was placed (see [Adjustments](#adjustments)).
- `:unmatched`: for a support, the supported unit isn't following a matching order, so a support to hold for a unit that moves is unmatched. For a convoy, no matching army move went by convoy, which includes an army that went by land.
- `:cut`: the support was cut, including when the supporter itself was dislodged (DATC 6.D.17).
- `:disrupted`: the convoy did not stand: this convoying fleet was dislodged, or the paradox rule of a convoy paradox set it aside and treated it as a hold (`dislodged` tells which). Other fleets on the same route are not marked.
- `:given`: the support or the convoy was given.
- `:disbanded`: the unit was removed by a `Disband`: a dislodged unit in a retreat phase (see [Retreats](#retreats)), or a unit of the board in an adjustment phase, whether ordered or removed by civil disorder (see [Adjustments](#adjustments)).
- `:ignored`: the order passed checking, but it had no effect, and only an adjustment phase gives this result. Either its power had already used up its allowance of builds or disbands, or an earlier carried-out order had already used the same province (a build) or the same unit (a disband). It is kept apart from `:void`, which always means that the order failed checking (see [Adjustments](#adjustments)).

Two further promises:

- The result of a support or a convoy never depends on whether the move it helped succeeded.
- A condition with the same name gets the same symbol under every order type (`:void`, `:unmatched`, `:given`), and within an order type no two different conditions share a symbol. The cases grouped under `:bounced` (a bounce, a standoff and a lost head-to-head battle) count as one condition, and so do the two cases of `:ignored` (the allowance used up, and the place or unit already used). The reading is per order class: `:succeeded` for a move, a retreat and a build are three conditions of three classes, and the symbol is not shared between two conditions of one class.

### The dislodged flag

An outcome's `dislodged` is `true` only on the outcome of the order the unit actually followed: its owner's legal order, or its implied hold. The outcome of a void order always has `dislodged: false`, and a `Build` or a `Disband` is void in a movement phase, so its flag is `false` there. So a support can be both `:cut` and dislodged, and a hold can be both `:held` and dislodged. In a retreat phase and in an adjustment phase every `dislodged` flag is `false`.

### Void orders

Each of these is `:void`, and none of them raises:

- an order that fails checking;
- an order from a power that doesn't own the unit;
- an order for a unit that isn't on the board.

When a unit's owner gave no legal order for it in a movement phase, the unit gets an implied hold, which other units can still support (DATC 4.E.1). A retreat, disband or build order in a movement phase is void too (a `Build` is void in a retreat phase as well).

```ruby
result = TA.adjudicate(start, [O::Hold.new(power: :france, at: :lon)])
result.outcomes.first.result             # => :void
result.outcomes.find { _1.order.at == :lon && !_1.submitted }.result   # => :held
```

### Convoy routing

These rules decide whether an army's move goes by land or by convoy. They give the DATC's preferred results for 4.A.3.

- A move to a province the army can't reach by land goes by convoy.
- A `MoveViaConvoy` only ever uses the convoy route.
- A plain `Move` to a province the army can reach by land goes by convoy when a fleet of the army's own power gives a matching convoy order that passes checking (DATC 6.G.1, 6.G.7, 6.G.19). Otherwise it goes by land.
- Once a move goes by convoy, it never falls back to the land route, even if the convoy is disrupted or was never ordered (DATC 6.G.8, 6.G.11, 6.G.20).
- The route may use fleets of any power, and it doesn't have to pass through the fleet whose order showed the intent to convoy (DATC 6.G.6).

These examples use `ln` from [Legal orders](#legal-orders): England's army in London and fleet in the North Sea. Yorkshire borders London, so the army could also go by land.

```ruby
by_sea = TA.adjudicate(ln, [O::Move.new(power: :england, at: :lon, destination: L.new(province: :yor)),
                            O::Convoy.new(power: :england, at: :nth, from: :lon, to: :yor)])
by_sea.outcomes.map(&:result)            # => [:succeeded, :given]   (the army went by sea)
by_land = TA.adjudicate(ln, [O::Move.new(power: :england, at: :lon, destination: L.new(province: :yor))])
by_land.outcomes.map(&:result)           # => [:succeeded, :held]    (by land; the fleet's implied hold)
```

### Convoy paradoxes

*The flag arrived in 0.2.0; the outcomes of a flagged board are specified from 0.3.0.*

When the orders hold a convoy paradox, `adjudicate` sets `paradox: true` and settles the paradox by Szykman's rule (DATC 4.A.2, recorded in `ruleset.md`). The flag is `true` exactly when the orders hold a convoy paradox, as defined under [Terms used in adjudication](#terms-used-in-adjudication), and `false` otherwise; settling the paradox does not clear it.

The rule: each convoying fleet that is part of the paradox is treated as if it had been ordered to hold instead of to convoy. The army it carried then has no route through it, so its move fails when every one of its routes goes through such a fleet, and everything else is adjudicated as usual: the fleet can be attacked, supported and dislodged like any holding fleet. Convoys that are not part of the paradox are untouched. A fleet set aside this way has the convoy result `:disrupted`, whether or not it was dislodged. Every outcome of a flagged board, and the next position, follow from this and are specified; the next position is a valid `TA::Position`.

The flag is set for each paradox case of 6.F and 6.G (6.F.14 to 6.F.18, 6.F.22 to 6.F.24, 6.F.26 to 6.F.28 and 6.G.11, see [DATC scope](#datc-scope)), and clear for 6.F.19, 6.F.20, 6.F.21, 6.F.25 and 6.F.29.

The position below has the shape of the simplest convoy paradox (DATC 6.F.14). France's army in Brest attacks London by convoy, which would cut the support from London. That support decides whether the convoying fleet in the English Channel is dislodged.

```ruby
paradox_pos = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, ownership: {},
  dislodged_units: [], standoffs: [],
  units: [TA::Unit.new(power: :england, type: :fleet, location: L.new(province: :lon)),
          TA::Unit.new(power: :england, type: :fleet, location: L.new(province: :wal)),
          TA::Unit.new(power: :france, type: :army, location: L.new(province: :bre)),
          TA::Unit.new(power: :france, type: :fleet, location: L.new(province: :eng))])
result = TA.adjudicate(paradox_pos, [
  O::Move.new(power: :england, at: :wal, destination: L.new(province: :eng)),
  O::SupportMove.new(power: :england, at: :lon, from: :wal, to: :eng),
  O::Move.new(power: :france, at: :bre, destination: L.new(province: :lon)),
  O::Convoy.new(power: :france, at: :eng, from: :bre, to: :lon)])
result.paradox                           # => true
result.outcomes.map(&:result)            # => [:succeeded, :given, :no_route, :disrupted]
result.outcomes.last.dislodged           # => true   (the fleet was set aside, and Wales takes the Channel)
```

### The next position

The `position` of a movement-phase result (since 0.2.0) is a snapshot taken after the moves. It has:

- the same season and year, with phase `:retreat`, whether or not any unit was dislodged;
- in `units`, every unit that wasn't dislodged, at its location after the moves;
- in `dislodged_units`, each dislodged unit, with `attacker_from` (a province, no coast) and `by_convoy` (DATC 4.A.5, 6.H.11, 6.H.12);
- in `standoffs`, every province left empty by a standoff;
- the same supply-center ownership as before.

In the example below, Germany's army in Bohemia moves into Vienna with support from Tyrolia, and dislodges Austria's holding army.

```ruby
vienna = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, ownership: {},
  dislodged_units: [], standoffs: [],
  units: [TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie)),
          TA::Unit.new(power: :germany, type: :army, location: L.new(province: :boh)),
          TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr))])
result = TA.adjudicate(vienna, [
  O::Hold.new(power: :austria, at: :vie),
  O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
  O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)])
[result.outcomes.first.result, result.outcomes.first.dislodged]   # => [:held, true]
result.position.dislodged_units
# => [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie)),
#                           attacker_from: :boh, by_convoy: false)]
result.position.units.find { _1.location.province == :vie }.power   # => :germany
```

The real next phase (the new season, phase and year) is `TA.next_phase`'s (see [The next phase](#the-next-phase)): pass it the position of an adjudication's result, and it says which phase to play next. The change of supply-center ownership after a fall is `TA.capture_centers` (see [Ownership after a fall](#ownership-after-a-fall)), which `TA.next_phase` calls. `TA.adjudicate` also resolves a retreat position (see [Retreats](#retreats)) and an adjustment position (see [Adjustments](#adjustments)).

### DATC scope

Adjudication gives the DATC v3.4 preferred results for the movement test cases 6.A to 6.G. The retreat cases 6.H.1 to 6.H.17 and the retreat step of 6.F.7 are under [Retreats](#retreats), and the build and civil-disorder cases of 6.I and 6.J under [Adjustments](#adjustments). Case by case, with the status of each, the result is in [the DATC compliance report](datc-compliance.md).

- **Encoding.** A move marked "via convoy" in the DATC's notation is a `MoveViaConvoy`. Every other move is a `Move`.
- **Matching a result** means the same moves succeed and fail, the same units are dislodged, and the units end in the same places. Outcome labels may differ, since DATC 4.E.2 leaves naming free.

The exceptions are:

- the departures 6.B.2 and 6.B.12, recorded in `ruleset.md`;
- 6.B.9, which is not encoded: a support names a province only, so the coast the case turns on can't be written in an order (see `ruleset.md`).

6.B.14, which is a build, is not a movement fixture: it is one of the adjustment cases (see [DATC scope for adjustments](#datc-scope-for-adjustments)).

The paradox cases (6.F.14 to 6.F.18, 6.F.22 to 6.F.24, 6.F.26 to 6.F.28 and 6.G.11) are required too, with the results of Szykman's rule, which the DATC prefers. 6.F.19, 6.F.20, 6.F.21, 6.F.25 and 6.F.29 hold no paradox under the preferred rules, so they are required with the paradox flag clear.

## Errors

*Arrives in 0.1.0, except the adjudication errors, which arrive in 0.2.0, and the errors of the new entry points, which arrive in 0.3.0.*

The gem has one error class, `TA::InvalidInput`, a subclass of `StandardError`, with no subclasses of its own. Rescuing it catches every input error the gem raises, with one exception: calling `new` with a missing or unknown keyword raises Ruby's own `ArgumentError`, as it does for any `Data` class. `from_h` raises `TA::InvalidInput` for a missing or unknown key.

It is raised for:

- a bad hash, or a missing or unknown `format` (see [Value objects](#value-objects));
- a coast in a province field (see [Province fields and location fields](#province-fields-and-location-fields));
- an impossible value object (see [Impossible objects](#impossible-objects));
- an unknown power, province or coast given to a map query, or a bad unit type or location given to `Map#adjacent?` (see [Map](#map));
- an argument of the wrong class given to `TA.check`, `TA.legal_orders`, `TA.retreat_options`, `TA.adjustment_counts`, `TA.capture_centers`, `TA.legal_builds` or `TA.next_phase` (the last five from 0.3.0) or (from 0.2.0) `TA.adjudicate`;
- from 0.3.0, a position in the movement phase given to `TA.next_phase`: it is never the end of a phase (see [The next phase](#the-next-phase));
- from 0.2.0, one power giving two orders that name the same province, whether or not a unit stands there, in a movement phase or (from 0.3.0) a retreat phase (see [Adjudicating a movement phase](#adjudicating-a-movement-phase)). In an adjustment phase it raises nothing: the later legal order is `:ignored` (see [Adjustments](#adjustments)).

Every message includes the offending key or value. The one exception, from 0.2.0, is three messages for impossible adjudication objects (a void order that is dislodged, a move that succeeded and was dislodged, and a submitted outcome after an implied hold). They name the rule that was broken, not a value.

A rules failure is never an exception. A broken rule shows up as a rejection reason from `TA.check` (from 0.2.0, also as an outcome from `TA.adjudicate`). Once positions and orders have been built without raising, checking, listing legal orders and (from 0.3.0) listing retreat options and builds raise nothing else, and from 0.2.0 neither does adjudicating. From 0.3.0, `TA.next_phase` also raises for a position in the movement phase.

```ruby
O.from_h({"format" => 1, "type" => "hold", "power" => "england"})                            # missing "at"
O.from_h({"format" => 1, "type" => "hold", "power" => "england", "at" => "xyz"})             # unknown identifier
TA::Position.from_h(start.to_h.merge("year" => "1901"))                                      # wrong type
O.from_h({"format" => 1, "type" => "hold", "power" => "england",
          "at" => {"province" => "spa", "coast" => "nc"}})                                   # coast in a province field
# each raises TA::InvalidInput, for example: "at" must be a province identifier (a String), got {"province" => "spa", "coast" => "nc"}
```

## Retreats

*Arrives in 0.3.0.*

After a movement phase, `TA.adjudicate` returns a position in the retreat phase (see [The next position](#the-next-position)): its `dislodged_units` holds every unit that must retreat, and its `standoffs` every province left empty by a standoff. This section says what a dislodged unit may do there and how the phase is resolved. The three entry points of the movement phase look at the position's `phase`: `TA.check` and `TA.legal_orders` take retreat-phase orders, and `TA.adjudicate` resolves the phase. One more entry point, `TA.retreat_options`, lists where a unit may go. Only a dislodged unit has orders in this phase.

The examples use `vienna` and `result`, from [The next position](#the-next-position): Germany's army from Bohemia dislodged Austria's army in Vienna. They also use these two names:

```ruby
retreat = result.position                         # the retreat position that adjudication gave
austrian_army = TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie))
```

### Retreat orders

Two more classes of `TA::Order`, with the fields and hash form of the other orders (`format`, `type`, `power`, `at`). `at` is the province the unit was dislodged from.

- `TA::Order::Retreat`, type `"retreat"`, with `destination`: a location field, so a fleet names the coast it goes to, as for a move.
- `TA::Order::Disband`, type `"disband"`: the unit is removed. A unit that gets no legal order is disbanded anyway; the order exists so that a player can choose it and the result can say so.

```ruby
O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal)).to_h
# => {"format" => 1, "type" => "retreat", "power" => "austria", "at" => "vie", "destination" => {"province" => "gal", "coast" => nil}}
O::Disband.new(power: :austria, at: :vie).to_h
# => {"format" => 1, "type" => "disband", "power" => "austria", "at" => "vie"}
```

### The rule for a retreat

A dislodged unit may retreat to a location when all of these hold. Each failing one gives the reason in brackets, and they are tried in this order.

1. It isn't the unit's own province (`:own_province`).
2. The unit can reach it in one step by its own movement: an army by land, a fleet from the coast it stands on. A convoy never carries a retreat (`:not_reachable`; DATC 6.H.13).
3. The coast fits, as for a move: an army names none (`:coast_not_allowed`), and a fleet going to a split-coast province names a coast it can reach (`:coast_required`, `:coast_unreachable`).
4. It isn't the province the attack came from (`:attacker_province`; DATC 6.H.5, 6.H.10), unless the attack came by convoy, when that province is open like any other (`by_convoy`; DATC 6.H.11, 6.H.12). The whole province is closed, so both coasts are (DATC 6.H.15, 6.H.16).
5. No unit of `units` stands there (`:occupied`).
6. It isn't a province left empty by a standoff (`:standoff`; DATC 6.H.6). A standoff closes the whole province, so both coasts of a split-coast province are closed (DATC 6.H.17).

### `TA.retreat_options(position, unit)`

Returns the locations the unit may retreat to under the rule above, as an `Array` of `TA::Location`, sorted by province and then coast. `unit` is a unit that a dislodged-unit entry of the position holds (same power, type and location). An empty list means the unit has nowhere to go and will be disbanded (DATC 6.H.16). It is `[]`, never an error, when the position isn't in the retreat phase or the unit isn't one of its dislodged units; a unit in `units` is not. An argument that isn't a `TA::Position` or a `TA::Unit` raises `TA::InvalidInput`.

```ruby
TA.retreat_options(retreat, austrian_army)
# => [L.new(province: :bud), L.new(province: :gal), L.new(province: :tri)]   # Bohemia is the attacker's, Tyrolia is occupied
```

An attack that came by convoy leaves its origin open, and a standoff closes a province:

```ruby
convoyed = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :retreat, ownership: {}, standoffs: [],
  units: [TA::Unit.new(power: :france, type: :army, location: L.new(province: :mar)),
          TA::Unit.new(power: :france, type: :army, location: L.new(province: :bur))],
  dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar)),
                                          attacker_from: :gas, by_convoy: true)])
italian_army = TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar))
TA.retreat_options(convoyed, italian_army)
# => [L.new(province: :gas), L.new(province: :pie), L.new(province: :spa)]   # Burgundy is occupied
contested = TA::Position.from_h(convoyed.to_h.merge("standoffs" => ["pie"]))
TA.retreat_options(contested, italian_army)
# => [L.new(province: :gas), L.new(province: :spa)]   # Piedmont was left empty by a standoff
```

### Checking a retreat order

`TA.check(position, order)` takes `Order::Retreat` and `Order::Disband` besides the six movement orders (and `Order::Build`, see [Adjustments](#adjustments)). Every order first needs a position in the phase its class belongs to (the six movement orders to a movement phase, `Retreat` to a retreat phase, `Build` to an adjustment phase, and `Disband` to a retreat phase or an adjustment phase; a `Disband` in an adjustment phase is judged under [Adjustments](#adjustments)). In a retreat phase an order then needs a dislodged unit at `at`, and that unit to belong to `power`. The reasons are in the table under [Rejection reasons](#rejection-reasons). For a retreat order, `:no_such_unit` means no dislodged unit stands at `at`, so a unit that wasn't dislodged is `:no_such_unit` too. A `Retreat` is legal exactly when its destination is one of the unit's retreat options.

```ruby
to = ->(province) { O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: province)) }
TA.check(retreat, to.(:bud)).legal                                  # => true
TA.check(retreat, to.(:boh)).reasons                                # => [:attacker_province]
TA.check(retreat, to.(:tyr)).reasons                                # => [:occupied]
TA.check(retreat, to.(:par)).reasons                                # => [:not_reachable]
TA.check(retreat, O::Disband.new(power: :austria, at: :vie)).legal  # => true
TA.check(retreat, O::Hold.new(power: :austria, at: :vie)).reasons   # => [:wrong_phase]   (no supports, convoys or other moves in a retreat phase)
TA.check(vienna, to.(:gal)).reasons                                 # => [:wrong_phase]
```

### Legal orders in a retreat position

For a dislodged unit of a retreat position, `TA.legal_orders(position, unit)` is the `Disband` first (the order the unit follows when nobody orders it), then one `Retreat` for each option, by destination province and then coast. It agrees with `TA.check` exactly, as in the movement phase. For a unit that isn't a dislodged unit of the position, the list is empty. In an adjustment position the list is empty too, unless the unit is one of the position's units and its power has disbands due, when it is that unit's `Disband` (see [Legal builds and disbands](#legal-builds-and-disbands)).

```ruby
TA.legal_orders(retreat, austrian_army).first        # => O::Disband.new(power: :austria, at: :vie)
TA.legal_orders(retreat, austrian_army).drop(1).map { _1.destination.province }   # => [:bud, :gal, :tri]
```

### Adjudicating a retreat phase

`TA.adjudicate(position, orders)` takes a position in the retreat phase and any orders, and returns a `TA::Adjudication`. Each dislodged unit follows its owner's legal order for it, or else an implied `Disband`. Legal `Retreat` orders that name the same destination province all fail, even when they name different coasts (DATC 6.H.7, 6.H.8). An order that fails checking is void and takes no part, so an illegal retreat never makes a legal one fail (DATC 6.H.10). A movement order given in a retreat phase is void (DATC 6.H.1, 6.H.2, 6.H.4), and so is a `Build`.

- `outcomes`: one for each order passed in, in the order given, then one implied `Disband` for each dislodged unit with no legal order, sorted by province, with `submitted: false`.
- A `Retreat` outcome is `:void`, `:bounced` (another unit retreats to the same province, so all of them are disbanded) or `:succeeded`. A `Disband` outcome is `:void` or `:disbanded`. Every `dislodged` flag is `false`: nothing is dislodged in a retreat phase.
- `paradox` is `false`.
- `position`: the same season, year and phase `:retreat`; `units` holds every unit that wasn't dislodged and each unit that retreated, at its destination; `dislodged_units` and `standoffs` are empty; `ownership` is unchanged. A retreat-phase position with an empty `dislodged_units` is the "retreat phase is over" state: resolving it gives the same units and no outcomes. The next season, phase and year come from `TA.next_phase`, which takes this position as the end of the retreat phase. After a fall it first passes it through `TA.capture_centers` for the change of supply-center ownership (see [Ownership after a fall](#ownership-after-a-fall) and [The next phase](#the-next-phase)).

It raises `TA::InvalidInput` for an argument of the wrong class, and for two orders from one power that name the same province, whatever their classes. Nothing else raises.

```ruby
moved = TA.adjudicate(retreat, [O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal))])
moved.outcomes.map(&:result)                                  # => [:succeeded]
moved.position.units.any? { _1.power == :austria && _1.location.province == :gal }   # => true
[moved.position.phase, moved.position.dislodged_units, moved.position.standoffs, moved.paradox]   # => [:retreat, [], [], false]
gone = TA.adjudicate(retreat, [])                             # no order: the unit is disbanded
gone.outcomes
# => [TA::Outcome.new(order: O::Disband.new(power: :austria, at: :vie), result: :disbanded, submitted: false, dislodged: false)]

clash = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {}, standoffs: [], units: [],
  dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :bla)), attacker_from: :ank, by_convoy: false),
                    TA::DislodgedUnit.new(unit: TA::Unit.new(power: :turkey, type: :fleet, location: L.new(province: :aeg)), attacker_from: :ion, by_convoy: false)])
TA.adjudicate(clash, [O::Retreat.new(power: :russia, at: :bla, destination: L.new(province: :bul, coast: :ec)),
                      O::Retreat.new(power: :turkey, at: :aeg, destination: L.new(province: :bul, coast: :sc))]).outcomes.map(&:result)
# => [:bounced, :bounced]   # both coasts are one province
```

### DATC scope for retreats

Retreats give the DATC v3.4 preferred results for the retreat cases 6.H.1 to 6.H.17 and for the retreat step of 6.F.7. Each is a fixture that starts from the movement phase, so the retreat position it uses is the one `TA.adjudicate` gives. A retreat order is encoded as a `Retreat` (or a `Disband`), and a movement-class order given in a retreat phase as the movement order it is.

## Adjustments

*Arrives in 0.3.0.*

After a fall, each power's supply centers decide its adjustment phase: a power with more centers than units may build, a power with more units than centers must disband. This section says how the count is worked out, how ownership changes after a fall, what a build or a disband may be, and how the phase is resolved. The three entry points of the earlier phases look at the position's `phase`: `TA.check` and `TA.legal_orders` take adjustment-phase orders, and `TA.adjudicate` resolves the phase. Three more are new: `TA.adjustment_counts`, `TA.capture_centers` and `TA.legal_builds`. Only the position's `phase` picks the rules; its season is not looked at.

The examples use these positions. `russia` owns its four home centers and has no unit; `france` owns Paris and has an army there and one in Picardy; `germany` owns Kiel, Munich and Warsaw and has armies in Prussia and Silesia.

```ruby
board = ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
army = ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) }
russia = board.([], {mos: :russia, sev: :russia, stp: :russia, war: :russia})
france = board.([army.(:france, :par), army.(:france, :pic)], {par: :france})
germany = board.([army.(:germany, :pru), army.(:germany, :sil)], {kie: :germany, mun: :germany, war: :germany})
```

### Counts

`TA.adjustment_counts(position)` returns seven `TA::AdjustmentCount` values, one for each power, sorted by power. Each holds `power`, `centers` (the supply centers `ownership` gives the power), `units` (its units in `units`), `builds` (`centers - units` when that is positive, else 0) and `disbands` (`units - centers` when that is positive, else 0). It looks at `ownership` and `units` only, so it works for a position of any phase, and it doesn't count dislodged units. An `AdjustmentCount` is a read-only query result: an immutable `Data` object with no hash form and no `format`. `builds` is the number of builds a power is entitled to. How many it can place depends on its free home centers, which `TA.legal_builds` shows. A power that owns no center and has no unit has nothing to do, and every count of it is 0.

```ruby
TA.adjustment_counts(france).find { _1.power == :france }
# => #<data Trucebearer::Adjudicator::AdjustmentCount power=:france, centers=1, units=2, builds=0, disbands=1>
TA.adjustment_counts(germany).find { _1.power == :germany }.builds   # => 1
```

### Ownership after a fall

`TA.capture_centers(position)` returns the position with its `ownership` updated: in a position of season `:fall`, every supply center that holds a unit of `units` belongs to that unit's power afterwards. A center that holds no unit keeps its owner, or stays unowned. Nothing else changes, and a dislodged unit captures nothing. In a spring position it returns the position unchanged. It never decides that a fall is over: `TA.next_phase` calls it once the fall's retreat phase is over, then decides whether the adjustment phase is needed. A power with disbands due always needs it; a power owed builds needs it only when `TA.legal_builds` lists at least one build for it, since a phase in which nothing could be ordered would only keep the host waiting. This refines the plain reading of `TA.adjustment_counts` ("builds above 0"), which would play an adjustment phase for a power that is owed builds but has nowhere to build (see [The next phase](#the-next-phase)).

```ruby
fall = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [army.(:germany, :bel)], ownership: {}, dislodged_units: [], standoffs: [])
TA.capture_centers(fall).ownership   # => {bel: :germany}
```

### Build orders

`TA::Order::Build` is a ninth order class, type `"build"`. Fields: `power`, `at` (a province field, the home center), `unit_type` (`:army` or `:fleet`) and `coast` (a coast of `at`, or `nil`; it defaults to `nil`). A fleet built in a split-coast province names the coast. A coast that the province doesn't have raises `TA::InvalidInput`, like any location. An army that names a coast, or a fleet that names none in a split-coast province, can still be made as an object, and checking refuses it. A disband in this phase is the `Order::Disband` of the retreat phase, with `at` the province of one of the power's units.

```ruby
O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc).to_h
# => {"format" => 1, "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "sc"}
```

### The rule for a build and for a disband

A build is legal when all of these hold, tried in this order, the first failing one giving its reason: the position is in the adjustment phase (`:wrong_phase`); the power has builds due (`:no_builds_due`); the province is a home center of the ordering power (`:not_home_center`, DATC 6.I.6); the power owns it now (`:center_not_owned`, 6.I.5); no unit of `units` stands in it, on any coast (`:occupied`, 6.I.3, 6.I.4); a fleet needs a province that can hold one (`:fleet_not_allowed`, 6.I.2); an army names no coast (`:coast_not_allowed`); a fleet in a split-coast province names a coast (`:coast_required`, 6.B.14). A disband in an adjustment position is legal when: a unit of `units` stands at `at` (`:no_such_unit`), it belongs to `power` (`:foreign_unit`), and the power has disbands due (`:no_disbands_due`). `TA.check` judges one order and the position only, never another order. A dislodged unit left in a position's `dislodged_units` is not on the board in this phase, so it blocks no build.

```ruby
TA.check(russia, O::Build.new(power: :russia, at: :stp, unit_type: :fleet)).reasons          # => [:coast_required]
TA.check(russia, O::Build.new(power: :russia, at: :bel, unit_type: :army)).reasons           # => [:not_home_center]
TA.check(france, O::Disband.new(power: :france, at: :gol)).reasons                           # => [:no_such_unit]
TA.check(france, O::Disband.new(power: :france, at: :pic)).legal                             # => true
```

### Legal builds and disbands

`TA.legal_builds(position, power)` returns the `Build` orders the power may legally give, by province, then army before fleet, then coast. It is `[]` when the position isn't in the adjustment phase or the power has no builds due. `TA.legal_orders(position, unit)` in an adjustment position is the unit's `Disband` when it is one of the position's units and its power has disbands due, else `[]`. Each agrees with `TA.check` exactly. A `position` that isn't a `TA::Position`, a `power` that isn't a power identifier, or a `unit` that isn't a `TA::Unit` raises `TA::InvalidInput`.

```ruby
TA.legal_builds(russia, :russia).map { [_1.at, _1.unit_type, _1.coast] }
# => [[:mos, :army, nil], [:sev, :army, nil], [:sev, :fleet, nil], [:stp, :army, nil], [:stp, :fleet, :nc], [:stp, :fleet, :sc], [:war, :army, nil]]
TA.legal_orders(france, army.(:france, :par))   # => [O::Disband.new(power: :france, at: :par)]
TA.legal_orders(germany, army.(:germany, :pru)) # => []
```

### Adjudicating an adjustment phase

`TA.adjudicate(position, orders)` takes a position in the adjustment phase and orders of any of the nine classes. Each order is first checked alone: one that fails is `:void`. The legal orders are then carried out in the order given: a `Build` while its power has builds left and no earlier build used the province, a `Disband` while its power has disbands left and no earlier disband removed the unit; a legal `Build` or `Disband` that can't be carried out is `:ignored` and does nothing (DATC 6.I.1, 6.I.7, 6.J.1, 6.J.2). A power that orders fewer builds than its count makes fewer: unordered builds are not made, and there are no default builds (DATC 4.D.7). A power that removes too few units has the rest removed by civil disorder, one at a time: the unit farthest from the power's owned supply centers first (the fewest steps over the map's province graph, whatever the unit or the province, a coast making no difference), then fleets before armies, then by the province's English name (DATC 6.J.3 to 6.J.12). Each such removal is an implied `Disband` with `submitted: false`.

- `outcomes`: one for each order passed in, in the order given, then one implied `Disband` for each unit removed by civil disorder, sorted by province. A `Build` outcome is `:void`, `:succeeded` or `:ignored`; a `Disband` outcome is `:void`, `:disbanded` or `:ignored`. No outcome is dislodged.
- `paradox` is `false`.
- `position`: the same season and year and phase `:adjustment`; `units` holds the surviving and the built units; `ownership` is unchanged; `dislodged_units` and `standoffs` are empty. **An adjudicated adjustment position is the "adjustment over" state:** the next position is the spring of the next year, which `TA.next_phase` works out (see [The next phase](#the-next-phase)). Nothing in the position tells a pending adjustment phase from a finished one (a power may have declined builds and so still show a count), so this is the contract.
- It raises `TA::InvalidInput` for an argument of the wrong class only. Two orders from one power that name one province don't raise in this phase: the later legal one is `:ignored`.

```ruby
build = ->(province) { O::Build.new(power: :germany, at: province, unit_type: :army) }
result = TA.adjudicate(germany, [build.(:war), build.(:kie), build.(:mun)])
result.outcomes.map(&:result)                         # => [:void, :succeeded, :ignored]
result.position.units.map { _1.location.province }    # => [:kie, :pru, :sil]
TA.adjudicate(france, []).outcomes.map { [_1.order.at, _1.result, _1.submitted] }   # => [[:pic, :disbanded, false]]
TA.adjudicate(france, [O::Disband.new(power: :france, at: :pic), O::Disband.new(power: :france, at: :pic)]).outcomes.map(&:result)
# => [:disbanded, :ignored]
TA.adjudicate(nil, [])                                # raises TA::InvalidInput
```

### DATC scope for adjustments

Adjustments give the DATC v3.4 preferred results for the build cases 6.I.1 to 6.I.7 and 6.B.14 and the civil-disorder cases 6.J.1 to 6.J.12, each a fixture in the gem's specs (`spec/datc/adjustment/`). Where the DATC calls an extra order illegal (6.I.1, 6.I.7, 6.J.1, 6.J.2), the outcome is `:ignored` and the effect is the DATC's.

## The next phase

*Arrives in 0.3.0.*

After each phase is adjudicated, `TA.next_phase(position)` says which phase to play next: the fall that follows spring, the retreat phase only when a unit was dislodged, the adjustment phase only when someone has something to build or disband, the spring of the next year, or the end of the game when one power has won alone. It is one entry point, a pure function of the position: no orders, no clock, and nothing kept between calls. It returns a `TA::NextPhase`.

```ruby
TA.next_phase(position)    # => TA::NextPhase
```

### How each phase is read

A position can't tell a pending phase from a finished one, so the step reads each phase the one way the earlier entry points leave it. The caller's flow keeps to that.

| The position is | The step takes it to be | The next position |
|---|---|---|
| Phase `:movement` | Not the end of any phase: `TA.adjudicate` never returns one, so a caller who passes one skipped a step | The step raises `TA::InvalidInput` |
| Phase `:retreat` with dislodged units | The result of a movement phase, with the retreat phase still to play | The same position, unchanged. The retreat phase is next. Nothing is skipped and nobody has won |
| Phase `:retreat`, no dislodged units, season `:spring` | The retreat phase is over, whether it was played or never needed | The fall of the same year, phase `:movement`, with the same units and ownership and no standoffs |
| Phase `:retreat`, no dislodged units, season `:fall` | The same, at the end of a year | `TA.capture_centers` makes the ownership change; then the solo victory is checked; then the adjustment phase follows, or the spring of the next year when it is skipped |
| Phase `:adjustment` | The adjustment phase is over: the caller passes the position `TA.adjudicate` returned for it | The spring of the next year, phase `:movement`, with the same units and ownership. Nothing is skipped and nobody has won |

So the flow is: after every `TA.adjudicate`, pass the position of its result to `TA.next_phase`, and play the phase of the position that comes back. A retreat position that still holds dislodged units comes back as it is, ready for the retreat orders; the adjudicated retreat phase is then passed to `TA.next_phase` again. Never pass a position that `TA.next_phase` returned in the adjustment phase to `TA.next_phase` again before that phase has been adjudicated: it would read as "adjustment over" and skip the phase. Two cautions for the app. First, look at `winner` before `position.phase`: the final position of a won game is in the retreat phase, so choosing the next screen from the phase alone would open an empty retreat phase. Second, an adjustment phase must be adjudicated even when no orders were entered (`TA.adjudicate(position, [])`): that is what applies the civil-disorder disbands, and `TA.next_phase` does not. A retreat position that holds no dislodged unit looks the same whether a retreat phase was played or was never needed, so the step reports nothing about a skipped retreat phase. Standoffs are dropped from every next position that is not a retreat position (a movement position can't hold them), and so are dislodged units. The season of an adjustment position is not looked at: the next position is always the spring of the next year.

The flow in code: a retreat position with a dislodged unit comes back as it is, and the adjudicated retreat phase is then passed on. It uses `army`, `L` and `O` of the [Adjustments](#adjustments) examples.

```ruby
movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
  units: [army.(:austria, :vie), army.(:germany, :boh), army.(:germany, :tyr)], ownership: {}, dislodged_units: [], standoffs: [])
moved = TA.adjudicate(movement, [O::Hold.new(power: :austria, at: :vie),
  O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
  O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)])
TA.next_phase(moved.position).position == moved.position   # => true   (a unit was dislodged: the retreat phase is next)
after = TA.next_phase(TA.adjudicate(moved.position, []).position)
[after.position.season, after.position.phase]       # => [:fall, :movement]
```

### `TA::NextPhase`

An immutable `Data` class carrying `format`. Fields: `position` (a `TA::Position`), `winner` (a power identifier, or `nil`) and `skipped` (`:adjustment`, or `nil`). Its hash form is `{"format" => 1, "position" => <position hash>, "winner" => <power string or nil>, "skipped" => <"adjustment" or nil>}`, and it round-trips through JSON like the other stored objects. These are impossible objects, and raise `TA::InvalidInput` on `new`, on `from_h` and on `Marshal.load`: a `skipped` other than `nil` or `:adjustment`; a `winner` that isn't a power identifier; a winner with a `skipped`; a winner whose position is not a fall retreat position with no dislodged unit and no standoff, or in which the winner owns fewer centers than `Map#victory_centers`; and a `skipped` of `:adjustment` whose position is not the spring in the movement phase.

The examples use the positions of the [adjustment examples](#adjustments), here at the end of a fall's retreat phase. `board` is the adjustment example's builder, and `over` turns a position into the same board in the retreat phase:

```ruby
board = ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
army = ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) }
france = board.([army.(:france, :par), army.(:france, :pic)], {par: :france})
germany = board.([army.(:germany, :pru), army.(:germany, :sil)], {kie: :germany, mun: :germany, war: :germany})
balanced = board.([army.(:france, :par)], {par: :france})
over = ->(position) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: position.units, ownership: position.ownership, dislodged_units: [], standoffs: []) }

step = TA.next_phase(over.(france))                  # one disband is due
[step.position.phase, step.position.season, step.skipped, step.winner]   # => [:adjustment, :fall, nil, nil]
TA.next_phase(over.(germany)).position.phase         # => :adjustment   (one build is due, Kiel is free)
step = TA.next_phase(over.(balanced))                # nothing to build or disband
[step.position.season, step.position.year, step.position.phase, step.skipped]   # => [:spring, 1902, :movement, :adjustment]
step.to_h.keys                                       # => ["format", "position", "winner", "skipped"]
TA::NextPhase.from_h(JSON.parse(JSON.generate(step.to_h))) == step   # => true
TA.next_phase(TA::Map.classic.starting_position)     # raises TA::InvalidInput: a movement position is not the end of a phase
TA.next_phase(nil)                                   # raises TA::InvalidInput
```

### When the adjustment phase is skipped

After a fall, the adjustment phase is played when some power has something to do, and skipped otherwise. A power with `disbands` above 0 in its [count](#counts) always has something to do. A power with `builds` above 0 has something to do only when `TA.legal_builds` lists at least one build for it: a power that is owed builds but has no free home center can't act, and an empty phase would only keep the host waiting. This refines the plain reading of "builds above 0", which the adjustment rules left to the next-phase step; `TA.adjustment_counts` still shows the build. When no power has anything to do, the next position is the spring of the next year and `skipped` is `:adjustment`.

### The solo victory

A power wins alone when it owns at least `Map#victory_centers` supply centers (18 of 34 on the classic map): more than half, so two powers can never reach it at once. It is checked once a year, at the end of the fall, right after the ownership change and before the adjustment phase. It is not checked in the spring, and not again after the adjustment phase, where ownership never changes. When a power has won, the game is over and no adjustment phase is played: `winner` is that power, `skipped` is `nil`, and `position` is the final position, the fall retreat position after the ownership change, with no dislodged unit and no standoff. Passing that position to `TA.next_phase` again gives the same result. The other entry points still work on any position, but the step never leaves a won position, so an app that carries on a won game has to build the following positions itself. Ending a game is the app's act.

```ruby
owned = TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] }
step = TA.next_phase(over.(board.([], owned)))
[step.winner, step.position.phase, step.skipped]     # => [:germany, :retreat, nil]
TA.next_phase(step.position) == step                 # => true
```

### What is left out

A draw (a vote of the players), a year limit (a house rule; the year only ever goes up by one, after an adjustment or a skipped adjustment, and nothing bounds it) and the elimination of a power (it has no center and no unit, which `TA.adjustment_counts` already shows) are not rules the gem decides, so none of them has a result here.

## Change rules

See `../AGENTS.md`, under "Changing the interface" and "Releases".
