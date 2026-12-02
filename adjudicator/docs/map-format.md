# The map data format

A map is a data file, never code: no province, adjacency or unit appears in a Ruby file. The gem has one map, the classic map, in `data/maps/classic.yml`. This page describes the file and how the gem reads it. What callers can ask of the map is in [`interface.md`](interface.md#map).

## Why YAML

The file is YAML, read with the Ruby standard library. A map of 75 provinces is written by hand, and it helps to keep a note beside an entry that needs one (why a fleet can pass between two coastal provinces, say), which JSON can't do. A neighbor list reads as one line per province. YAML and JSON are both in the standard library, so neither adds a dependency.

YAML reads some bare words as booleans or numbers, and the file guards against that in two ways:

- Every identifier is a quoted string, so it parses as a `String`. The data spec checks that no identifier is anything else.
- The loader reads the file only with the safe loader, with no permitted classes and no aliases, so it builds plain data and never arbitrary objects. The file never holds a Ruby symbol: the loader turns identifiers into symbols, except the map identifier, which stays the `String` `"classic"`.

## Provenance

The file is written independently from public geographic knowledge and the game's terms of art, and a comment at its head says so. It is not derived from a scan or image of any edition's board, it is not copied or translated from another engine's data files, and it holds no text from the rulebook or the DATC. No name in it contains or echoes the game's trademarked name or its three-letter prefix.

## What the file holds

| Key | Holds |
|---|---|
| `map` | The map identifier, `"classic"` |
| `victory_centers` | How many supply centers win alone: an integer above half of the map's supply centers and no more than all of them (18 of 34 for the classic map) |
| `powers` | The seven powers, each `{ id, name }` |
| `provinces` | The 75 provinces, one entry each, in the form below |
| `armies` | Army adjacency: a province identifier mapped to the list of provinces an army can step to |
| `fleets` | Fleet adjacency: a location mapped to the list of locations a fleet can step to |
| `starting_units` | The 22 units of spring 1901, each `{ power, type, province }` and, for a fleet on a split-coast province, a `coast` |

A province entry has `id`, `name` and `type` (`inland`, `coastal` or `sea`). It adds `supply_center: true` for a supply center, `home` (a power identifier) for a home center, and `coasts` (a list) for the three split-coast provinces `bul`, `spa` and `stp`. The identifiers, names, types, supply centers and home powers match the province table in [`interface.md`](interface.md#provinces).

- **Locations.** In `fleets`, a location is the province identifier, or `"province/coast"` (for example `"spa/nc"`) where the province has split coasts. A fleet location on a split-coast province always names its coast, and a location of any other province never does. Army lists use province identifiers only, since coasts play no part for an army.
- **Both sides.** Each adjacency is written from both ends, so a spec can check symmetry against the data and not against code that made it symmetric. The two coasts of one province are never neighbors of each other.
- **Land and sea.** No army list names a sea province, and no fleet list names an inland one.

## How the gem reads it

- `TA::Map.classic` builds the map when `lib/trucebearer/adjudicator/map.rb` loads, which happens once per process, so the map is shared by every thread and a repeated call costs nothing. It takes no path, and nothing in the public interface loads another file. The file is found relative to the gem's own `lib` directory, so it works from a checkout and from an installed gem. It ships in the gem (the gemspec packs `data/`).
- The map, its `Power` and `Province` records, and every list it returns are frozen. The records are query results, not value objects: they have no `from_h`, and any `to_h` they have is not part of the contract. Lists are sorted by identifier.
- `Map#adjacent?` answers from lookups built at load time and never scans the map.
- The loader checks nothing about the file beyond what reading it needs, with one exception: `victory_centers` must meet the rule in the table, or loading raises `TA::InvalidInput`. A damaged file is a defect of the gem and is not caller input, so a missing or malformed file raises the read or parse error as it is. Integrity is the job of `spec/trucebearer/adjudicator/map_data_spec.rb`, which reads the file with the standard library alone, without the loader, and checks the identifiers, the symmetry and the coast rules above and the starting units (a known power, type, province and coast).
- `Map#starting_units`, which turns the starting units into `Location`s, is internal. `Map#starting_position` builds on it.

A second map would be a second file in `data/maps/` in this format. A schema or a validating loader becomes worth writing then; it isn't needed for one map that the gem's own specs check.
