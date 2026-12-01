# trucebearer-adjudicator

A rules engine, written in plain Ruby, for adjudicating orders in the board game Diplomacy. It has no dependency on Rails. Maps are loaded from data files, and behavior is specified by original test fixtures derived from the DATC scenarios.

The gem is the engine behind [Trucebearer](https://github.com/plainprogrammer/trucebearer#readme). You may depend on it from your own projects under the terms of the AGPL-3.0-or-later (`LICENSE`); see [TRADEMARKS.md](https://github.com/plainprogrammer/trucebearer/blob/main/TRADEMARKS.md) for how the name may be used.

## Install

```sh
gem install trucebearer-adjudicator
```

Or in a `Gemfile`:

```ruby
gem "trucebearer-adjudicator"
```

Then `require "trucebearer/adjudicator"`. The gem has no runtime dependencies, and RubyGems checks that your Ruby is new enough to run it.

Status: the 0.3 series holds the classic map, the value objects, order checking, legal orders, and the whole cycle of a game year: adjudication of a movement phase with convoys (convoy paradoxes are settled by Szykman's rule), retreat phases, adjustment phases, and the next phase with the solo victory. The public interface is described in [docs/interface.md](https://github.com/plainprogrammer/trucebearer/blob/main/adjudicator/docs/interface.md) (the latest on GitHub; the "Documentation" link on RubyGems shows the page as of the version you install). Where each DATC test case stands is in [docs/datc-compliance.md](https://github.com/plainprogrammer/trucebearer/blob/main/adjudicator/docs/datc-compliance.md).
