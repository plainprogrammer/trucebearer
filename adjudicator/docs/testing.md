# How the gem is tested

The gem is written test first, with RSpec (`bundle exec rspec`, or `bundle exec rake`). For rules behavior the DATC case is the test: a hand-written fixture with the case's section number as its name. This page records how the fixtures and the independent references are built, so a new case or a changed rule is tested the same way as the existing ones. The rules themselves are in [`ruleset.md`](ruleset.md) and the algorithm in [`algorithm.md`](algorithm.md).

## Layout

| Path | Holds |
|---|---|
| `spec/trucebearer/adjudicator/` | Unit specs, one file per area; also the specs that run every example of `interface.md` |
| `spec/datc/` | Movement-phase DATC fixtures; `spec/datc/retreat/` and `spec/datc/adjustment/` hold the other two phases |
| `spec/next_phase/` | Hand-written scenarios for the step between phases and the solo victory, which the DATC has no cases for |
| `spec/support/` | The fixture loaders, the random-board makers and the independent references |
| `spec/datc_report/` | The checks of the compliance report (see the last section) |
| `spec/release_tools/` | The release script's specs, and `packaging_spec.rb`, which pins the packaged file list and the gemspec's metadata |
| `spec/docs/` | The guards of the documents: no reference to a retired build-history document, and the YARD coverage of the public interface |

The development dependencies are `rspec`, `rake` and `yard`. Fixtures are read with the standard library's `yaml`.

## DATC fixtures

A fixture is written by hand from the case's position and expected result, named by its DATC section number (`6.B.2.yml`). It never copies the DATC's prose or commentary, not even in a comment: the `summary` is one sentence in the gem's own words, and a spec fails when a summary shares a run of eight or more words with the reference copy. Fixtures are read with the safe YAML loader (no permitted classes, no aliases), so a fixture can only be plain data. A loader refuses an unknown key at any level, an unknown reason or result, a `case` that doesn't match the file name, and a malformed position, naming the file in the message.

Short notation, expanded by the loader: a location is `"spa/nc"` or `"par"`, and an order is the hash form from [`interface.md`](interface.md) without `format`, which the loader adds.

**Movement fixtures** (`spec/datc/*.yml`; the format is described at the head of `spec/support/datc.rb`):

- `case`, `summary`, `position` (`units`: `{power, type, at}`) and `orders` are required. Each order carries `check: {legal: true}` or `{legal: false, reason: <symbol text>}`, and the checking runner runs every one.
- A case that is adjudicated adds `after:` and a `result:` on every order, and optionally `dislodged: true`. `after` holds `units` (every unit that wasn't dislodged, at its final place), `dislodged` (`{power, type, at, from, by_convoy}`) and `standoffs`. The fixture lists the submitted orders only: the runner works out the implied holds from the fixture itself, from the checks, so what the fixture expects doesn't depend on the engine. A file with no `after:` is a checking fixture only (the adjudication runner skips it, and a spec lists the skipped files, so a case can't be left out by accident).
- `departure: true` marks the cases where the gem's result departs from the DATC's preferred one (6.B.2, 6.B.12); the fixture states the gem's result. `paradox: true` marks a convoy paradox: it needs an `after:` and a result on every order, and the flag must come back set.
- Only movement fixtures may carry `departure` or `paradox`; the retreat and adjustment loaders reject both.
- A case the gem can't express is not encoded, and the reason is recorded in the compliance report's table (today only 6.B.9, since a support carries no coast).
- Cases encoded without the unit's coast (6.B.7, 6.B.8, 6.B.10, 6.B.11, 6.B.15 to 6.B.17) give the preferred result under the province-only reading that `ruleset.md` records.

**Retreat fixtures** (`spec/datc/retreat/`; `spec/support/datc_retreat.rb`) start from the movement phase, so the retreat position is produced by `TA.adjudicate` and checked against what the fixture says: `position.units` and `orders` (the movement phase), `dislodged` (each with `options`, which `TA.retreat_options` must give), `standoffs`, `retreats` (each with its `check` and `result`) and `after.units`.

**Adjustment fixtures** (`spec/datc/adjustment/`; `spec/support/datc_adjustment.rb`) hold an adjustment position and its orders: `position.units`, `position.ownership`, `counts` (`{power: {builds, disbands}}`), `orders` (with `check` and `result`), `implied` (the civil-disorder disbands, in province order) and `after.units`.

**Next-phase scenarios** (`spec/next_phase/`, named by a number and a slug; `spec/support/next_phase_fixtures.rb`): `summary`; `given` (the position: `season`, `year`, `phase`, `units`, `ownership` or `owners` joined with it, optional `dislodged` and `standoffs`); and `expect` (`position`, either the string `same` or a mapping like `given`, plus `winner` and `skipped`). The step has no DATC cases, so these scenarios and the whole-year walks below take their place.

## Independent references

For every phase there is a slow reference in `spec/support/` that writes the rules again from `interface.md` and the map's data, and checks the engine on many seeded random boards. **A reference never reuses the engine's code**: it doesn't call the resolver, `Reach`, `Retreats`, `Adjustments` or `PhaseStep`, nor `TA.capture_centers`, `TA.adjustment_counts`, `TA.legal_builds` or `Map#victory_centers`. That independence is the point; a reference built from the code it checks would agree with its bugs.

- **Movement** (`reference.rb`): given a position, orders and a choice of which moves succeed, it works out every other fact (routes, cuts, strengths, dislodgements) and says whether the choice is consistent with the conditions. For a small board it tries every choice, applies circular movement, and says the board holds a convoy paradox when no consistent choice is left or more than one is. The engine's `paradox` flag must equal that, on every board. This is the check behind the argument in `algorithm.md`.
- **Retreat** (`retreat_reference.rb`) rewrites the retreat rule from the map's adjacency and the position. **Adjustment** (`adjustment_reference.rb`) rewrites the build and disband rules, and works the civil-disorder distances out by Floyd-Warshall over every pair of provinces where the gem searches from the centers. **Next phase** (`next_phase_reference.rb`) counts centers from `ownership` and units from `units`, finds a free home center from the map, and takes the threshold as half the supply centers plus one.

**Random boards** are made from a seeded `Random`, so a failure is reproducible from its seed. `random_boards.rb` makes movement boards that hold no convoy: plain ones, and ones built around a hard shape (a circle of moves, a head-to-head battle, a supporter attacked from the province its support aims at, a unit attacked from three sides). `random_convoy_boards.rb` starts from an army, a chain of one to three fleets at sea and a destination across them, then adds an attack on a carrying fleet with supports, a unit on the destination that supports that attack (the shape of the simplest paradox), a swap, and random legal orders. `retreat_boards.rb` and `adjustment_boards.rb` do the same for their phases. **Whole-year walks** (`next_phase_walks.rb`) start in spring 1901 and go through the phases with orders, calling `TA.adjudicate` and then `TA.next_phase`, until a power wins or spring 1903 begins; the starts are biased so the sample reaches every kind of step (a near miss and a winner, crowded home centers, fights that leave a retreat phase pending, and plain boards of at most 12 units).

## Legal orders: agreement and speed

- **Agreement in both directions**, over the full candidate space (11,482 orders for a unit) and not over the generator's own candidates: every listed order passes `TA.check`, and every order `TA.check` accepts is listed. It runs on sampled positions (the starting position, split coasts, a convoy chain, a non-movement phase, the stress position below) and on fixed-seed random boards. It runs with the ordinary suite, at about a second per 22 units.
- **Speed.** Targets on a development laptop: the starting position's 22 units under 100 ms, a 34-unit mid-game board under 250 ms, and a stress position (a fleet in each of the 19 seas and an army in each of the first 20 coastal provinces, 39 units) under 1 s. Absolute timings differ by machine, so the specs use coarse ceilings that can't flake (1 s and 5 s) and one relative guard in the same example: filtering every candidate through `TA.check` for the 22 starting units takes at least ten times as long as `TA.legal_orders`. That guard is what catches a fall back to filtering every candidate, and it holds on any machine. Timing uses `Process.clock_gettime(Process::CLOCK_MONOTONIC)` and the standard library only.

## The interface examples

Every Ruby example in [`interface.md`](interface.md) runs as a passing spec (`interface_examples_spec.rb`, `check_examples_spec.rb`, `legal_orders_examples_spec.rb`, `adjudicate_examples_spec.rb`, `retreat_examples_spec.rb`, `adjustment_examples_spec.rb`, `next_phase_examples_spec.rb`). Some specs also read `interface.md` itself: the table of rejection reasons and their order, the list of impossible objects, the province table, and the list of results. Keep those headings and tables in their present shape, or change the spec that reads them in the same pull request.

## The DATC compliance report

`docs/datc-compliance.md` is generated by `bin/datc_report` from the fixtures and `docs/ruleset.md`; never edit it by hand. Run `bin/datc_report` and commit the result whenever a fixture or `ruleset.md` changes; `bin/datc_report --check` exits 1 when the page is stale and writes nothing. The staleness spec in `bundle exec rspec` fails the same way.

- **Statuses.** Each of the 176 chapter 6 cases is *preferred*, *preferred by the paradox rule*, *departure* or *not encoded*. A fixture decides the status: only a movement fixture can be a departure or a paradox case, so a case with only a retreat or adjustment fixture is preferred, and a case with two fixtures (6.F.7) must have two that agree, or generation fails. A case counts as checked because every encoded case runs in `bundle exec rspec`; the page records no result of its own.
- **Facts the fixtures can't give** sit in one small table in the generator, in the gem's own words: why a case isn't encoded, which `ruleset.md` row a departure rests on, the one-line description of each section, the marker that finds the `ruleset.md` row for Szykman's rule (among the rows whose DATC cell is exactly `4.A.2`, the one that mentions a convoy paradox; generation fails unless exactly one row matches), and the notes for the cases encoded without a coast or holding no paradox. Which `ruleset.md` rows decide a case is read from the file, cited by the text of the DATC cell and, where several rows share it, by position among them.
- **Rules of the script.** Standard library only (no gem beyond the development dependencies); it never loads the engine or runs a case; it reads the DATC case numbers from the reference copy by the id pattern `6.<A to J>.<number>` only, and copies no title or sentence from it; it reads every input as UTF-8, writes UTF-8 with LF line endings, and gives the same bytes whatever the order the files are read in or the locale; it writes nowhere but its output path. Its input and output paths default to the repository's and can be given, so the specs run it on altered copies.
- **What the specs check.** That the page matches the fixtures byte for byte; that every case of the reference copy is accounted for (and that dropping a fixture, adding an unknown one, or breaking a citation fails with a message naming the case); that every link and anchor on the page resolves; and that the page shares no run of eight or more words with the reference copy, including a proof that the check itself catches a run. Each failure message names the command that repairs it, `bin/datc_report`, or the case at fault.
