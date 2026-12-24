# trucebearer-adjudicator: instructions for agents

You are working on the rules engine. It is a plain Ruby gem. It takes a position and a set of orders and returns the outcome of each order and the next position. Read the root `AGENTS.md` too; its shared rules apply here.

## The boundary

- **The gem knows:** maps as data, powers, provinces, coasts, units, order types, checking a single order against a position, adjudicating a full set of orders for a phase, retreat options, adjustment counts, working out the next phase and a solo victory, and the resulting position.
- **The gem does not know:** games, seats, accounts, hosts, clocks, persistence, HTTP, or how anything is displayed.
- **No Rails.** Don't depend on Rails, ActiveSupport or anything in `web/`. Prefer the standard library. A runtime dependency needs an Issue that explains why first.
- What crosses the boundary is the gem's value objects: immutable `Data` classes with a documented hash form (`to_h` and `from_h`). Anything the app stores carries a `format` version, so any phase can be replayed. `docs/interface.md` is the contract with the app.

## Names

- Gem: `trucebearer-adjudicator`. Module: `Trucebearer::Adjudicator`. Require path: `trucebearer/adjudicator`.
- Code lives under `lib/trucebearer/adjudicator/`.

## Layout

| Path | Holds |
|---|---|
| `lib/trucebearer/adjudicator/` | The engine |
| `data/maps/` | Map definitions as data files: provinces, coasts, adjacencies, supply centers, home centers, the victory threshold. The classic map comes first. Maps are never code |
| `spec/` | Unit specs, and the guards of the documents in `spec/docs/` (no reference to a retired spec, YARD coverage of the public interface) |
| `spec/datc/` | DATC scenarios encoded as original, data-driven fixtures |
| `spec/next_phase/` | Hand-written scenarios for the step between phases and the solo victory, which the DATC has no cases for |
| `docs/interface.md` | The public interface the app relies on: behavior, hash forms, reasons, results and errors. The types, parameters and raises of each method are YARD tags in `lib/`, built with `bundle exec yard doc`; the two never repeat each other |
| `docs/ruleset.md` | Every rules choice the engine makes, with the DATC section that decides it |
| `docs/datc-compliance.md` | The DATC compliance report: every chapter 6 case and its status. Generated from the fixtures by `bin/datc_report`; regenerate it and commit the result whenever a fixture or `docs/ruleset.md` changes. A spec in `bundle exec rspec` fails when it is stale |
| `docs/map-format.md` | The map data file: its format, how the gem reads it, and where the map data comes from |
| `docs/algorithm.md` | How the engine decides: the movement conditions, convoys, the paradox rule, and how legal orders are generated. For a person changing the engine; internal |
| `docs/testing.md` | How the gem is tested: the fixture formats, the independent references, the random boards, the speed targets and the rules of the compliance report |
| `docs/reference/` | Reading material kept as-is. It holds `datc-v3.4.html`, the DATC v3.4 reference copy |
| `CHANGELOG.md` | Changes since the last release, under "Unreleased" |
| `.yardopts` | The YARD options: what `yard doc` reads and where it writes (`doc/`, which is never committed) |
| `bin/` | Development and release scripts. `bin/release_tools/` is the release script's own code, and `bin/datc_report_tools/` is the DATC report script's; neither is gem code and neither ships |

The gem skeleton was written by hand to fit this layout. It holds the gemspec, `Gemfile`, `Gemfile.lock`, `Rakefile`, `.rspec`, `.gitignore`, the entry point `lib/trucebearer/adjudicator.rb` with its `version.rb`, and `spec/spec_helper.rb`. Don't run `bundle gem` over the folder.

Run the specs with `bundle exec rspec`; `bundle exec rake` does the same. Development dependencies are `rspec`, `rake` and `yard` only, and they go in the `Gemfile`, not the gemspec, so the gem has no runtime dependencies. `yard` builds the API documentation from the tags in `lib/` (`bundle exec yard doc`, configured by `.yardopts`), so the types, raises and examples of the public interface live next to the code they describe and cannot drift from it; the output goes in `doc/` and `.yardoc/`, which are ignored and never committed, and `yard` is never a runtime dependency. Commit `Gemfile.lock`. When the version changes, regenerate it with `bundle lock --local` (`bin/release` does this for you; run `bundle install` if a gem is missing locally). The project's own Ruby is the one pinned in the root `.ruby-version`, but the gemspec doesn't read it: its `required_ruby_version` is a fixed `>= 4.0`, because the published gem may be used outside this project, so it supports Ruby 4.0 until Ruby ends support for it. The `Gemfile` names no Ruby: Dependabot picks one from the gemspec's minimum and puts it in place of any `ruby` line in its working copy, and an exact one would stop the specs running on any other Ruby. The gemspec allows `gem push` to `https://rubygems.org` only, and requires multi-factor sign-in for it. `spec/release_tools/packaging_spec.rb` pins the file list and this metadata.

## How to work

1. Pick up Issues labeled `adjudicator`. A request Issue gives example input and expected output. Turn that example into your first failing spec.
2. Write the test first. For rules behavior, the DATC scenario is the test.
3. **DATC fixtures** (format and loaders in `docs/testing.md`) are written by hand from the scenario's position and expected result. Name each one by its DATC section number (for example `6.A.1`). Never copy the document's prose or commentary, not even in a comment.

   The reference for those section numbers is the unmodified copy at `docs/reference/datc-v3.4.html` (DATC v3.4). It is for reading only. Write fixtures and `docs/ruleset.md` entries in your own words, and never quote it. Don't edit, reformat or replace the file, and don't add another copy of the DATC anywhere. It never ships in the gem.
4. Where the DATC leaves a choice open, record the option you chose and why in `docs/ruleset.md`.
5. The algorithm follows Kruijswijk's approach in "The Math of Adjudication": decision-based resolution with explicit handling of paradoxes. This choice is proposed, not final; raise it in an Issue if it doesn't hold up.

## Specs and documents

A feature gets a spec and a plan while it is built (a folder named for its Issue number, under `specs/` in this gem's `docs/` folder); they are working documents. The pull request that ships the feature folds the spec's lasting rules into the documents above (`docs/interface.md`, `docs/ruleset.md`, `docs/algorithm.md`, `docs/map-format.md`, `docs/testing.md`), states each rule once as a present-tense fact with its reason, and deletes the spec and the plan. Git history and the merged pull requests keep the record. The documents above describe the gem as it is now: never write that an earlier spec said one thing and a later one changed it.

No code comment, test or description cites a spec, a decision number or an acceptance criterion: give the reason itself, or point at a section of a document (for example `docs/algorithm.md, "Convoy paradoxes"`). `spec/docs/retired_specs_spec.rb` fails when one comes back.

Every public class and method that `docs/interface.md` names carries YARD tags (`@param`, `@return`, `@raise`; `@example` where `interface.md` has no example). `bundle exec yard stats --list-undoc` must list nothing for it, `bundle exec yard doc` must build with no warning, and `spec/docs/yard_coverage_spec.rb` checks both. Internal modules are tagged `@private`.

## Changing the interface

Anything in `docs/interface.md` is a promise to the app.

- If a pull request changes it, update `docs/interface.md`, add an entry under "Changed" in `CHANGELOG.md`, and open an Issue with the "Interface change" template so the app side knows what to do at the next upgrade.
- `format` goes up only when an existing hash form changes. A new member of an existing set (an order type, a result symbol, a rejection reason) is an addition and leaves it at 1; a value that uses the new member can't be read by an older release of the gem.
- Additions go under "Added". They don't need an Issue for the app.

## Releases

The app uses tagged releases only, so it sees nothing until a release exists.

- Before 1.0, any minor version (0.x.0) may change the interface. Patch versions (0.x.y) never do.
- Release with `bin/release major|minor|patch|X.Y.Z`. It bumps the version, moves the "Unreleased" entries in `CHANGELOG.md` under `## X.Y.Z (date)` and leaves a fresh empty "Unreleased", regenerates `Gemfile.lock`, commits "Release adjudicator-vX.Y.Z", and creates the tag `adjudicator-vX.Y.Z`.
- It refuses to run when the working tree has any uncommitted change anywhere in the repository (a dry run is refused too), when "Unreleased" has no entries, or when the tag already exists. It warns when you are not on `main`.
- `bin/release --dry-run minor` prints the plan and writes nothing. Run it first.
- It never pushes. It prints the `git push --atomic` command; you run it after checking the commit.
- **Publishing.** The name is final, and every tagged release from 0.3.1 on is published to RubyGems. The maintainer does it, with their own RubyGems account and multi-factor sign-in, after the tag is pushed: check out the tag (a clean checkout, since the gemspec packs whatever sits under `lib/` and `data/`), then `gem build trucebearer-adjudicator.gemspec` and `gem push trucebearer-adjudicator-X.Y.Z.gem` in `adjudicator/`. `bin/release` neither builds nor pushes the gem. Never run `gem push` yourself. A `.gem` you build to inspect it goes outside the repository, and is never committed. The app still pins the gem by git tag, not by RubyGems version.
